require 'rails_helper'
require 'support/shared_examples/admin_route'

RSpec.describe 'Admin' do
  describe 'GET /admin/users' do
    it_behaves_like 'an admin-only route', :get, -> { admin_users_path }
  end

  describe 'GET /admin/users/:id' do
    let(:user) { create(:user) }

    it_behaves_like 'an admin-only route', :get, -> { admin_user_path(user) }
  end

  describe 'GET /admin/recipes' do
    it_behaves_like 'an admin-only route', :get, -> { admin_recipes_path }
  end

  describe 'GET /admin/recipes/:id' do
    let(:recipe) { create(:recipe) }

    it_behaves_like 'an admin-only route', :get, -> { admin_recipe_path(recipe) }
  end

  describe 'GET /admin/categories' do
    it_behaves_like 'an admin-only route', :get, -> { admin_categories_path }
  end

  describe 'GET /admin/categories/:id' do
    let(:category) { create(:category) }

    it_behaves_like 'an admin-only route', :get, -> { admin_category_path(category) }
  end

  describe 'GET /admin/meals' do
    it_behaves_like 'an admin-only route', :get, -> { admin_meals_path }
  end

  describe 'GET /admin/meals/:id' do
    let(:meal) { create(:meal) }

    it_behaves_like 'an admin-only route', :get, -> { admin_meal_path(meal) }
  end

  context 'when viewing meals as an admin' do
    let(:admin) { create(:user, is_admin: true) }
    let(:owner) { create(:user) }
    let(:meal) { create(:meal, user: owner, name: 'Family dinner') }

    before do
      cookies[Clearance.configuration.cookie_name] = admin.remember_token
    end

    it 'lists meals belonging to other users' do
      meal
      get admin_meals_path

      expect(response.body).to include('Family dinner', owner.email)
    end

    it 'makes meals available in the admin navigation' do
      get admin_users_path

      expect(response.body).to include('href="/admin/meals"')
    end

    it 'searches meals by name' do
      meal
      create(:meal, user: owner, name: 'Different meal')
      get admin_meals_path, params: { search: 'Family dinner' }

      expect(response.body).not_to include('Different meal')
    end

    it 'links recipe dishes to the admin recipe page' do
      recipe = create(:recipe, user: owner, name: 'Roast chicken')
      create(:meal_dish, meal: meal, name: nil, recipe: recipe)

      get admin_meal_path(meal)

      expect(Capybara.string(response.body)).to have_link('Roast chicken', href: admin_recipe_path(recipe))
    end

    it 'shows manually named dishes without a link' do
      create(:meal_dish, meal: meal, name: 'Rice')
      get admin_meal_path(meal)

      expect(Capybara.string(response.body)).to have_css('li', text: 'Rice')
      expect(Capybara.string(response.body)).to have_no_link('Rice')
    end

    context 'when a dish recipe has been deleted' do
      before do
        recipe = create(:recipe, user: owner, name: 'Roast chicken')
        create(:meal_dish, meal: meal, name: nil, recipe: recipe)
        recipe.destroy!
      end

      it 'shows the dish without a link' do
        get admin_meal_path(meal)

        expect(Capybara.string(response.body)).to have_css('li', text: 'Roast chicken')
        expect(Capybara.string(response.body)).to have_no_link('Roast chicken')
      end
    end

    it 'shows a descriptive title for an unnamed meal' do
      meal.update!(name: nil, date: Date.new(2026, 12, 29))
      get admin_meal_path(meal)

      expect(response.body).to include('Dinner - 2026-12-29')
    end
  end
end
