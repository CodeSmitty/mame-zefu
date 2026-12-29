require 'rails_helper'

RSpec.describe 'Meals' do
  let(:user) { create(:user) }
  let(:other_user) { create(:user) }

  describe 'GET /meals' do
    it 'shows the weekly plan' do
      get meals_path(as: user)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Meal Plan')
      expect(Capybara.string(response.body)).to have_css('section', count: 7)
    end

    it 'shows meals within a day in meal-type order' do
      %w[Snack Dinner Lunch Breakfast].each { |type| create(:meal, user:, meal_type: type) }
      get meals_path(as: user)
      day = Time.zone.today.strftime('%A, %B %-d')
      section = Capybara.string(response.body).find("section[aria-label='#{day}']")

      expect(section.all('article h3').map { |heading| heading.text.strip }).to eq(%w[Breakfast Lunch Dinner Snack])
    end

    it 'loads dishes and their recipes without per-record queries' do
      meals = create_weekly_recipe_dishes
      queries = dish_select_counts { get meals_path(as: user) }

      expect(response.body).to include(*meals.map { |meal| meal.meal_dishes.first.recipe.name })
      expect(queries).to all(be <= 1)
    end

    describe 'GET /meals/new' do
      it 'offers only the signed-in user recipes' do
        recipe = create(:recipe, user:, name: 'My recipe')
        other_recipe = create(:recipe, user: other_user, name: 'Private recipe')
        get new_meal_path(as: user)

        expect(response.body).to include(recipe.name)
        expect(response.body).not_to include(other_recipe.name)
      end
    end

    it 'redirects unauthenticated users' do
      get meals_path

      expect(response).to redirect_to(sign_in_path)
    end
  end

  describe 'GET /meals/:id' do
    it 'does not offer a meal show page' do
      meal = create(:meal, user:)
      get meal_path(meal, as: user)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'POST /meals' do
    it 'requires a meal type' do
      post meals_path(as: user), params: { meal: { date: Time.zone.today } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('Meal type can&#39;t be blank')
      expect(Capybara.string(response.body)).to have_css('input[name="meal[meal_type]"][required]', count: 4)
    end

    it 'retains a manually entered dish after validation fails' do
      post meals_path(as: user), params: {
        meal: { date: Time.zone.today, meal_dishes_attributes: { '0' => { selection: 'name:Green beans' } } }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('Green beans')
    end

    it 'creates a meal and linked dish' do # rubocop:disable RSpec/ExampleLength
      recipe = create(:recipe, user:)

      expect do
        post meals_path(as: user), params: {
          meal: {
            date: Time.zone.today,
            meal_type: 'Dinner',
            name: 'Taco Tuesday',
            meal_dishes_attributes: { '0' => { selection: "recipe:#{recipe.id}" } }
          }
        }
      end.to change(Meal, :count).by(1).and change(MealDish, :count).by(1)
    end

    it 'rejects another user recipe' do # rubocop:disable RSpec/ExampleLength
      other_recipe = create(:recipe, user: other_user)

      post meals_path(as: user), params: {
        meal: {
          date: Time.zone.today,
          meal_type: 'Dinner',
          meal_dishes_attributes: { '0' => { selection: "recipe:#{other_recipe.id}" } }
        }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(Meal.count).to eq 0
    end

    it 'rejects malformed dish selections' do # rubocop:disable RSpec/ExampleLength
      post meals_path(as: user), params: {
        meal: { date: Time.zone.today, meal_type: 'Dinner',
                meal_dishes_attributes: { '0' => { selection: 'recipe:invalid' } } }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(Meal.count).to eq 0
    end

    it 'creates a meal on a past date' do # rubocop:disable RSpec/ExampleLength
      past_date = Time.zone.today - 1.day
      post meals_path(as: user), params: {
        meal: { date: past_date, meal_type: 'Dinner',
                meal_dishes_attributes: { '0' => { selection: 'name:Toast' } } }
      }

      expect(response).to redirect_to(meals_path(date: past_date))
      expect(user.meals.last).to have_attributes(date: past_date)
      expect(user.meals.last.meal_dishes.first.name).to eq('Toast')
    end
  end

  describe 'PATCH /meals/:id/move' do
    let(:week) { Time.zone.today.beginning_of_week }
    let(:meal) { create(:meal, user:, date: week) }

    it 'moves to the previous day and keeps the displayed week' do
      patch move_meal_path(meal, as: user), params: { direction: 'previous', week: week.iso8601 }

      expect(response).to redirect_to(meals_path(date: week))
      expect(meal.reload.date).to eq(week - 1.day)
    end

    it 'moves to the next day and renders the updated week as a Turbo stream' do # rubocop:disable RSpec/ExampleLength
      patch move_meal_path(meal, as: user),
            params: { direction: 'next', week: week.iso8601 },
            headers: { 'ACCEPT' => 'text/vnd.turbo-stream.html' }

      expect(response.media_type).to eq('text/vnd.turbo-stream.html')
      expect(response.body).to include('target="meal-plan-days"')
      expect(meal.reload.date).to eq(week + 1.day)
    end

    it 'loads dishes and their recipes without per-record queries in the Turbo stream' do # rubocop:disable RSpec/ExampleLength
      meals = create_weekly_recipe_dishes
      queries = dish_select_counts do
        patch move_meal_path(meals.first, as: user),
              params: { direction: 'next', week: week.iso8601 },
              headers: { 'ACCEPT' => 'text/vnd.turbo-stream.html' }
      end

      expect(response.body).to include(*meals.map { |weekly_meal| weekly_meal.meal_dishes.first.recipe.name })
      expect(queries).to all(be <= 1)
    end

    it 'rejects invalid directions' do
      patch move_meal_path(meal, as: user), params: { direction: 'later', week: week.iso8601 }

      expect(response).to have_http_status(:bad_request)
      expect(meal.reload.date).to eq(week)
    end

    it 'rejects an invalid displayed week' do
      patch move_meal_path(meal, as: user), params: { direction: 'next', week: 'not-a-date' }

      expect(response).to have_http_status(:bad_request)
      expect(meal.reload.date).to eq(week)
    end

    it 'does not move another user meal' do
      other_meal = create(:meal, user: other_user, date: week)
      patch move_meal_path(other_meal, as: user), params: { direction: 'next', week: week.iso8601 }

      expect(response).to have_http_status(:not_found)
      expect(other_meal.reload.date).to eq(week)
    end

    it 'reports validation failures in Turbo responses' do # rubocop:disable RSpec/ExampleLength
      meal.update_column(:meal_type, 'Invalid') # rubocop:disable Rails/SkipsModelValidations
      patch move_meal_path(meal, as: user),
            params: { direction: 'next', week: week.iso8601 },
            headers: { 'ACCEPT' => 'text/vnd.turbo-stream.html' }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('Could not move meal')
      expect(meal.reload.date).to eq(week)
    end

    it 'reports validation failures without JavaScript' do
      meal.update_column(:meal_type, 'Invalid') # rubocop:disable Rails/SkipsModelValidations
      patch move_meal_path(meal, as: user), params: { direction: 'next', week: week.iso8601 }
      follow_redirect!

      expect(response.body).to include('Could not move meal')
      expect(meal.reload.date).to eq(week)
    end
  end

  describe 'PATCH /meals/:id' do
    it 'keeps reordered dishes in order after validation fails' do # rubocop:disable RSpec/ExampleLength
      meal = create(:meal, user:)
      first = create(:meal_dish, meal:, name: 'Rice')
      second = create(:meal_dish, meal:, name: 'Beans')
      patch meal_path(meal, as: user), params: {
        meal: { meal_type: '', meal_dishes_attributes: {
          '0' => { id: first.id, selection: 'name:Rice', position: 1 },
          '1' => { id: second.id, selection: 'name:Beans', position: 0 },
          '2' => { selection: 'name:Salad', position: 2 }
        } }
      }

      expect(response).to have_http_status(:unprocessable_content)
      rows = Capybara.string(response.body).all('[data-meal-form-target="dishes"] > [data-meal-form-target="dish"]')
      expect(rows.map { |row| row.find('select', visible: :all).value })
        .to eq(['name:Beans', 'name:Rice', 'name:Salad'])
      expect(meal.reload.meal_dishes.map(&:name)).to eq(%w[Rice Beans])
    end

    it 'moves a meal to a past date' do
      meal = create(:meal, user:)
      past_date = Time.zone.today - 1.day
      patch meal_path(meal, as: user), params: { meal: { date: past_date } }

      expect(response).to redirect_to(meals_path(date: past_date))
      expect(meal.reload.date).to eq(past_date)
    end

    it 'updates a meal already in the past' do
      meal = create(:meal, user:, date: Time.zone.today - 1.day)
      patch meal_path(meal, as: user), params: { meal: { name: 'Yesterday' } }

      expect(response).to redirect_to(meals_path(date: meal.date))
      expect(meal.reload.name).to eq('Yesterday')
    end

    it 'retains edited and cleared dishes when validation fails' do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      meal = create(:meal, user:)
      removed = create(:meal_dish, meal:, name: 'Rice')
      kept = create(:meal_dish, meal:, name: 'Beans')
      patch meal_path(meal, as: user), params: {
        meal: { date: meal.date, meal_type: '',
                meal_dishes_attributes: { '0' => { id: removed.id, selection: '' },
                                          '1' => { id: kept.id, selection: 'name:Salad' } } }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('Salad')
      rows = Capybara.string(response.body).all('[data-meal-form-target="dish"]')
      expect(rows.first.find('select', visible: :all).value).to eq('')
      expect(rows.first).to have_css('input[name$="[_destroy]"][value="0"]', visible: :all)
      expect(meal.reload.meal_dishes.map(&:name)).to contain_exactly('Rice', 'Beans')
    end

    it 'retains explicitly marked removals when validation fails' do # rubocop:disable RSpec/ExampleLength
      meal = create(:meal, user:)
      removed = create(:meal_dish, meal:, name: 'Rice')
      patch meal_path(meal, as: user), params: {
        meal: { meal_type: '', meal_dishes_attributes: { '0' => { id: removed.id, _destroy: '1' } } }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(Capybara.string(response.body)).to have_css('input[name$="[_destroy]"][value="1"]', visible: :all)
      expect(removed.reload.name).to eq('Rice')
    end

    it 'deletes cleared existing dishes and ignores empty new dishes' do # rubocop:disable RSpec/ExampleLength
      meal = create(:meal, user:)
      recipe = create(:recipe, user:)
      named = create(:meal_dish, meal:, name: 'Rice')
      linked = create(:meal_dish, meal:, recipe:, name: nil)
      kept = create(:meal_dish, meal:, name: 'Beans')
      patch meal_path(meal, as: user), params: {
        meal: { meal_dishes_attributes: [
          { id: named.id, selection: '' },
          { id: linked.id, selection: ' ' },
          { id: kept.id, selection: 'name:Beans' },
          { selection: '' }
        ] }
      }

      expect(response).to redirect_to(meals_path(date: meal.date))
      expect(meal.reload.meal_dishes).to contain_exactly(kept)
      expect(Recipe.exists?(recipe.id)).to be true
    end

    it 'deletes a cleared dish submitted as a single nested record' do # rubocop:disable RSpec/ExampleLength
      meal = create(:meal, user:)
      dish = create(:meal_dish, meal:, name: 'Rice')
      patch meal_path(meal, as: user), params: {
        meal: { meal_dishes_attributes: { id: dish.id, selection: '' } }
      }

      expect(meal.reload.meal_dishes).to be_empty
    end

    it 'does not delete an existing dish when its selection is omitted' do # rubocop:disable RSpec/ExampleLength
      meal = create(:meal, user:)
      dish = create(:meal_dish, meal:, name: 'Rice')
      patch meal_path(meal, as: user), params: {
        meal: { meal_dishes_attributes: { '0' => { id: dish.id, position: 0 } } }
      }

      expect(dish.reload.name).to eq('Rice')
    end

    it 'rejects malformed selections without deleting existing dishes' do # rubocop:disable RSpec/ExampleLength
      meal = create(:meal, user:)
      dish = create(:meal_dish, meal:, name: 'Rice')
      patch meal_path(meal, as: user), params: {
        meal: { meal_dishes_attributes: { '0' => { id: dish.id, selection: 'recipe:invalid' } } }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(dish.reload.name).to eq('Rice')
    end

    it 'updates and removes dishes independently' do # rubocop:disable RSpec/ExampleLength
      meal = create(:meal, user:)
      first = create(:meal_dish, meal:, name: 'Rice')
      second = create(:meal_dish, meal:, name: 'Beans')
      recipe = create(:recipe, user:)

      patch meal_path(meal, as: user), params: {
        meal: { date: meal.date, meal_type: 'Lunch',
                meal_dishes_attributes: { '0' => { id: first.id, selection: "recipe:#{recipe.id}" },
                                          '1' => { id: second.id, _destroy: '1' },
                                          '2' => { selection: 'name:Salad' } } }
      }

      expect(response).to redirect_to(meals_path(date: meal.date))
      expect(meal.reload.meal_dishes.map(&:display_name)).to contain_exactly(recipe.name, 'Salad')
      expect(first.reload.name).to be_nil
      expect(MealDish.exists?(second.id)).to be false
    end
  end

  describe 'DELETE /meals/:id' do
    it 'deletes the meal and returns to its week' do
      meal = create(:meal, user:, date: Time.zone.today - 2.weeks)

      expect { delete meal_path(meal, as: user) }.to change(Meal, :count).by(-1)
      expect(response).to redirect_to(meals_path(date: meal.date))
    end

    it "does not delete another user's meal" do
      meal = create(:meal, user: other_user)

      expect { delete meal_path(meal, as: user) }.not_to change(Meal, :count)
      expect(response).to have_http_status(:not_found)
    end
  end

  def create_weekly_recipe_dishes
    3.times.map do |index|
      meal = create(:meal, user:, date: Time.zone.today.beginning_of_week + index.days)
      recipe = create(:recipe, user:, name: "Recipe #{index}")
      create(:meal_dish, meal:, recipe:, name: nil)
      meal
    end
  end

  def dish_select_counts(&block)
    queries = []
    subscriber = lambda do |_name, _start, _finish, _id, payload|
      queries << payload[:sql] if payload[:sql].match?(/\A\s*SELECT\b/i)
    end
    ActiveSupport::Notifications.subscribed(subscriber, 'sql.active_record') do
      ActiveRecord::Base.uncached(&block)
    end
    %w[meal_dishes recipes].map do |table|
      queries.count { |sql| sql.match?(/\b(?:FROM|JOIN)\s+"?#{table}"?\b/i) }
    end
  end
end
