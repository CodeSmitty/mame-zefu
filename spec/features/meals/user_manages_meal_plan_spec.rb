require 'rails_helper'

RSpec.feature 'User manages the meal plan' do
  given(:user) { create(:user) }

  scenario 'shows seven day tiles with meals in their corresponding days' do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    start = Time.zone.today.beginning_of_week + 1.week
    meal = create(:meal, user:, name: 'Taco Tuesday', date: start + 1.day)
    create(:meal_dish, meal:, name: 'Street tacos')

    visit meals_path(as: user, date: start + 3.days)

    expect(page).to have_css('section.border-b.border-secondary', count: 7)
    expect(page.all('section h2').map(&:text)).to eq(
      (start..(start + 6.days)).map { |day| day.strftime('%A, %B %-d') }
    )
    within("section[aria-label='#{meal.date.strftime('%A, %B %-d')}']") do
      expect(page).to have_text('Taco Tuesday')
      expect(page).to have_text('Street tacos')
      expect(page).to have_css(
        "a[aria-label='Add meal on #{meal.date}'][href='#{new_meal_path(date: meal.date)}']", text: 'Add meal'
      )
    end
    expect(page).to have_css('section > a', text: 'Add meal', count: 7)
  end

  scenario 'moves a meal between days without reloading the page', :js do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    week = Time.zone.today.beginning_of_week
    meal = create(:meal, user:, date: week + 1.day, meal_type: 'Lunch', name: 'Moving lunch')
    create(:meal, user:, date: week, meal_type: 'Breakfast')
    create(:meal, user:, date: week, meal_type: 'Dinner')
    visit meals_path(as: user, date: week)
    page.execute_script('window.mealPlanStillLoaded = true')

    within("section[aria-label='#{(week + 1.day).strftime('%A, %B %-d')}']") do
      click_button 'Move meal to previous day'
    end
    expect(page).to have_css("section[aria-label='#{week.strftime('%A, %B %-d')}'] article", text: 'Moving lunch')
    within("section[aria-label='#{week.strftime('%A, %B %-d')}']") do
      expect(page.all('article h3').map(&:text)).to eq(['Breakfast', 'Lunch: Moving lunch', 'Dinner'])
      find('article', text: 'Moving lunch').click_button('Move meal to next day')
    end
    within("section[aria-label='#{(week + 1.day).strftime('%A, %B %-d')}']") do
      expect(page).to have_text('Moving lunch')
    end

    expect(page.evaluate_script('window.mealPlanStillLoaded')).to be true
    expect(meal.reload.date).to eq(week + 1.day)
    expect(page).to have_field('Week of', with: week.iso8601)
  end

  scenario 'positions meal move controls beside the card at desktop and mobile widths', :js do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    create(:meal_dish, meal:, name: 'Rice')
    visit meals_path(as: user, date: meal.date)

    [1280, 375, 320].each do |width|
      page.current_window.resize_to(width, 700)
      expect(find("article#meal_#{meal.id}").evaluate_script(<<~JS)).to be true
        (() => {
          this.scrollIntoView({ block: 'center' })
          const card = this.getBoundingClientRect()
          const buttons = [...this.querySelectorAll('button[aria-label^="Move meal"]')]
          const controls = buttons[0].closest('form').parentElement.getBoundingClientRect()
          return buttons.length === 2 && controls.left >= 0 && controls.right <= card.left &&
            Math.abs((controls.top + controls.bottom - card.top - card.bottom) / 2) < 1 &&
            buttons.every((button) => {
              const rect = button.getBoundingClientRect()
              return button.contains(document.elementFromPoint((rect.left + rect.right) / 2, (rect.top + rect.bottom) / 2))
            }) &&
            document.documentElement.scrollWidth <= innerWidth
        })()
      JS
    end
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  scenario 'moves meals outside the displayed week', :js do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    week = Time.zone.today.beginning_of_week
    first = create(:meal, user:, date: week, name: 'First meal')
    last = create(:meal, user:, date: week + 6.days, name: 'Last meal')
    page.current_window.resize_to(320, 700)
    visit meals_path(as: user, date: week)

    find('article', text: 'First meal').click_button('Move meal to previous day')
    expect(page).to have_no_text('First meal')
    find('article', text: 'Last meal').click_button('Move meal to next day')
    expect(page).to have_no_text('Last meal')

    expect(first.reload.date).to eq(week - 1.day)
    expect(last.reload.date).to eq(week + 7.days)
    expect(page).to have_field('Week of', with: week.iso8601)
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  scenario 'moves a meal without JavaScript' do # rubocop:disable RSpec/ExampleLength
    week = Time.zone.today.beginning_of_week
    meal = create(:meal, user:, date: week, name: 'Moving meal')
    visit meals_path(as: user, date: week)

    find('article', text: 'Moving meal').click_button('Move meal to previous day')

    expect(page).to have_no_text('Moving meal')
    expect(meal.reload.date).to eq(week - 1.day)
    expect(page).to have_field('Week of', with: week.iso8601)
  end

  scenario 'shows an error when a meal cannot be moved', :js do # rubocop:disable RSpec/ExampleLength
    week = Time.zone.today.beginning_of_week
    meal = create(:meal, user:, date: week)
    meal.update_column(:meal_type, 'Invalid') # rubocop:disable Rails/SkipsModelValidations
    visit meals_path(as: user, date: week)

    click_button 'Move meal to next day'

    expect(find('article', text: 'Invalid')).to have_css('[role="alert"]', text: 'Could not move meal')
    expect(meal.reload.date).to eq(week)
  end

  scenario 'changes week automatically when selecting a date', :js do # rubocop:disable RSpec/ExampleLength
    target = Time.zone.today.beginning_of_week + 2.weeks + 2.days
    meal = create(:meal, user:, date: target, name: 'Future dinner')
    visit meals_path(as: user)

    page.evaluate_async_script(<<~JS, target.iso8601)
      const done = arguments[arguments.length - 1]
      const input = document.getElementById("date")
      const date = arguments[0]
      const timer = setInterval(() => {
        if (!window.Stimulus?.getControllerForElementAndIdentifier(input.form, "filter")) return
        clearInterval(timer)
        input.value = date
        input.dispatchEvent(new Event("change", { bubbles: true }))
        done()
      }, 25)
    JS

    expect(page).to have_text(meal.name)
    expect(page).to have_field('Week of', with: target.beginning_of_week.strftime('%Y-%m-%d'))
    expect(page).to have_no_button('Go')
  end

  scenario 'navigates to adjacent weeks with grouped chevrons' do # rubocop:disable RSpec/ExampleLength
    week = Time.zone.today.beginning_of_week
    visit meals_path(as: user, date: week)

    within('nav[aria-label="Week navigation"]') do
      expect(page).to have_css('a[aria-label="Previous week"] svg')
      expect(page).to have_css('a[aria-label="Next week"] svg')
    end
    find('a[aria-label="Next week"]').click
    expect(page).to have_field('Week of', with: (week + 1.week).iso8601)
    find('a[aria-label="Previous week"]').click
    expect(page).to have_field('Week of', with: week.iso8601)
  end

  scenario 'aligns the week chevrons together on the right', :js do # rubocop:disable RSpec/ExampleLength
    visit meals_path(as: user)

    [1200, 1024].each do |width|
      page.current_window.resize_to(width, 900)
      positions = page.evaluate_script(<<~JS)
        (() => {
          const nav = document.querySelector('nav[aria-label="Week navigation"]')
          const [previous, next] = nav.querySelectorAll("a")
          return [previous.getBoundingClientRect().right, next.getBoundingClientRect().left,
            nav.getBoundingClientRect().right, nav.parentElement.parentElement.getBoundingClientRect().right]
        })()
      JS

      expect(positions[0]).to be <= positions[1]
      expect(positions[2]).to be_within(1).of(positions[3])
    end
  end

  scenario 'positions and styles the date picker across screen sizes', :js do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    visit meals_path(as: user)

    [1200, 1024, 1023, 768, 390, 375, 320].each do |width|
      page.current_window.resize_to(width, 900)
      layout = page.evaluate_script(<<~JS)
        (() => {
          const date = document.getElementById("date")
          const back = document.querySelector('[data-controller="history-back"]')
          const nav = document.querySelector('nav[aria-label="Week navigation"]')
          const icon = document.querySelector(".meal-plan-calendar-icon svg")
          const toolbar = date.form.parentElement.getBoundingClientRect()
          const heading = document.querySelector('h1').getBoundingClientRect()
          const header = document.querySelector('h1').parentElement.getBoundingClientRect()
          const bounds = date.getBoundingClientRect()
          const iconBounds = icon.getBoundingClientRect()
          const overlaps = (element) => {
            const rect = element.getBoundingClientRect()
            return bounds.left < rect.right && bounds.right > rect.left &&
              bounds.top < rect.bottom && bounds.bottom > rect.top
          }
          const style = getComputedStyle(date)
          const buttonStyle = getComputedStyle(back)
          return {
            offset: (bounds.left + bounds.right - toolbar.left - toolbar.right) / 2,
            headingBelow: heading.bottom <= bounds.top,
            headingAligned: heading.right <= bounds.left &&
              Math.abs((heading.top + heading.bottom - bounds.top - bounds.bottom) / 2) < 1 &&
              Math.abs(bounds.right - header.right) < 1,
            dateWidth: bounds.width,
            overlaps: overlaps(back) || overlaps(nav),
            matchesControl: style.borderColor === buttonStyle.borderColor &&
              style.color === buttonStyle.color && style.backgroundColor === buttonStyle.backgroundColor,
            matchesIcon: getComputedStyle(icon).stroke === style.color,
            iconTargetsDate: document.elementFromPoint(
              (iconBounds.left + iconBounds.right) / 2, (iconBounds.top + iconBounds.bottom) / 2
            ) === date,
            overflow: document.documentElement.scrollWidth > window.innerWidth
          }
        })()
      JS

      if width >= 1024
        expect(layout['offset']).to be_within(1).of(0)
        expect(layout['headingBelow']).to be true
      else
        expect(layout['headingAligned']).to be true
      end
      expect(layout['dateWidth']).to be <= 144
      expect(layout['overlaps']).to be false
      expect(layout['matchesControl']).to be true if width >= 1024
      expect(layout['matchesIcon']).to be true
      expect(layout['iconTargetsDate']).to be true
      expect(layout['overflow']).to be false
    end
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  scenario 'keeps week navigation accessible in a fixed mobile bar', :js do # rubocop:disable RSpec/ExampleLength
    week = Time.zone.today.beginning_of_week
    page.current_window.resize_to(320, 700)
    visit meals_path(as: user, date: week)

    layout = page.evaluate_script(<<~JS)
      (() => {
        const nav = document.querySelector('nav[aria-label="Week navigation"]')
        const bar = nav.parentElement
        window.scrollTo(0, document.documentElement.scrollHeight)
        const lastDay = document.querySelector('section:last-of-type > a').getBoundingClientRect()
        return {
          fixed: getComputedStyle(bar).position === 'fixed',
          atBottom: Math.abs(bar.getBoundingClientRect().bottom - window.innerHeight) < 1,
          contentVisible: lastDay.bottom <= bar.getBoundingClientRect().top
        }
      })()
    JS
    expect(layout.values).to all(be true)
    find('a[aria-label="Next week"]').click
    expect(page).to have_field('Week of', with: (week + 1.week).iso8601)
    find('a[aria-label="Previous week"]').click
    expect(page).to have_field('Week of', with: week.iso8601)
    click_link 'Back'
    expect(page).to have_current_path(meals_path(date: week + 1.week))
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  scenario 'matches the meal form action bar height on mobile', :js do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    page.current_window.resize_to(320, 700)
    visit meals_path(as: user)
    index_height = find('nav[aria-label="Week navigation"]').evaluate_script('this.parentElement.offsetHeight')

    visit new_meal_path
    new_height = find_button('Save').evaluate_script('this.parentElement.offsetHeight')
    visit edit_meal_path(meal)
    edit_height = find_button('Save').evaluate_script('this.parentElement.offsetHeight')

    expect([new_height, edit_height]).to eq([index_height, index_height])
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  scenario 'switches meal action bars together at the desktop breakpoint', :js do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    pages = [
      [meals_path(as: user), 'nav[aria-label="Week navigation"]'],
      [new_meal_path, 'button[form="meal_form"]'],
      [edit_meal_path(meal), 'button[form="meal_form"]']
    ]

    pages.each do |path, selector|
      visit path
      [639, 640, 768, 1023, 1024].each do |width|
        page.current_window.resize_to(width, 700)
        style = page.evaluate_script(<<~JS, selector)
          (() => {
            const bar = document.querySelector(arguments[0]).parentElement
            const style = getComputedStyle(bar)
            return [style.position, style.backgroundColor,
              Math.abs(bar.getBoundingClientRect().bottom - window.innerHeight) < 1]
          })()
        JS

        if width < 1024
          expect(style).to eq(['fixed', 'rgb(0, 0, 0)', true])
        else
          expect(style.values_at(0, 1)).to eq(['static', 'rgba(0, 0, 0, 0)'])
        end
      end
    end
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  scenario 'returns to the previous page from the meal plan', :js do # rubocop:disable RSpec/ExampleLength
    recipe = create(:recipe, user:)
    visit recipe_path(recipe, as: user)
    visit meals_path
    Selenium::WebDriver::Wait.new(timeout: 10).until do
      page.evaluate_script(<<~JS)
        !!window.Stimulus?.getControllerForElementAndIdentifier(
          document.querySelector('[data-controller="history-back"]'), 'history-back'
        )
      JS
    end
    click_link 'Back'

    expect(page).to have_current_path(recipe_path(recipe, as: user))
  end

  scenario 'returns to recipes without JavaScript' do
    visit meals_path(as: user)
    click_link 'Back'

    expect(page).to have_current_path(recipes_path)
  end

  scenario 'adds a meal to a past day from the weekly view' do # rubocop:disable RSpec/ExampleLength
    past_date = Time.zone.today - 1.week
    visit meals_path(as: user, date: past_date)
    find("a[aria-label='Add meal on #{past_date}']").click

    expect(page).to have_field('Date', with: past_date.iso8601)
    expect(find_field('Date')[:min]).to be_nil
    choose 'Dinner', allow_label_click: true
    fill_in 'Menu name (optional)', with: 'Past dinner'
    click_button 'Save'

    expect(page).to have_text('Past dinner')
    expect(user.meals.last.date).to eq(past_date)
  end

  scenario 'shows meal cards with the add button below them' do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    date = Time.zone.today
    create(:meal, user:, date:, meal_type: 'Lunch')
    dinner = create(:meal, user:, date:, meal_type: 'Dinner', name: 'Taco Tuesday')
    create(:meal_dish, meal: dinner, name: 'Street tacos')
    visit meals_path(as: user, date:)

    within("section[aria-label='#{date.strftime('%A, %B %-d')}']") do
      expect(page.all('article h3').map(&:text)).to eq(['Lunch', 'Dinner: Taco Tuesday'])
      expect(page).to have_css('article a[aria-label="Edit meal"]', count: 2)
      expect(page).to have_css("article:last-of-type + a[aria-label='Add meal on #{date}']")
      expect(page).to have_text('Street tacos')
      expect(page).to have_no_button('Delete')
      expect(page).to have_no_link('Copy')
    end
  end

  scenario 'links recipe dishes while leaving manually named dishes as text' do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    recipe = create(:recipe, user:, name: 'Roasted cauliflower')
    create(:meal_dish, meal:, recipe:, name: nil)
    create(:meal_dish, meal:, name: 'Rice')
    visit meals_path(as: user)

    within('article') do
      expect(page).to have_text('Rice')
      expect(page).to have_no_link('Rice')
      click_link recipe.name
    end
    expect(page).to have_current_path(recipe_path(recipe))
  end

  scenario 'subtly distinguishes recipe links from other dishes', :js do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    recipe = create(:recipe, user:, name: 'Roasted cauliflower')
    create(:meal_dish, meal:, recipe:, name: nil)
    create(:meal_dish, meal:, name: 'Rice')
    visit meals_path(as: user)
    find('article h3').hover

    link = find_link(recipe.name)
    link_style = link.evaluate_script(<<~JS)
      (() => {
        const style = getComputedStyle(this)
        return [style.color, style.textDecorationLine, style.textDecorationStyle]
      })()
    JS
    manual_color = find('article li', text: 'Rice').evaluate_script('getComputedStyle(this).color')

    expect(link_style).to eq([manual_color, 'underline', 'dotted'])
  end

  scenario 'shows the saved name without a link after a recipe is deleted' do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    recipe = create(:recipe, user:, name: 'Roasted cauliflower')
    create(:meal_dish, meal:, recipe:, name: nil)
    recipe.destroy!
    visit meals_path(as: user)

    within('article') do
      expect(page).to have_text('Roasted cauliflower')
      expect(page).to have_no_link('Roasted cauliflower')
    end
  end

  scenario 'deletes a meal from the edit page even if required fields are empty', :js do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:, date: Time.zone.today - 1.week)
    visit meals_path(as: user, date: meal.date)
    click_link 'Edit'
    find_field('Date')
    page.execute_script("document.getElementById('meal_date').value = ''")

    dismiss_confirm('Delete this meal?') { click_button 'Delete' }
    expect(Meal.exists?(meal.id)).to be true
    accept_confirm('Delete this meal?') { click_button 'Delete' }

    expect(page).to have_current_path(meals_path(date: meal.date))
    expect(page).to have_text('Meal was successfully removed.')
    expect(Meal.exists?(meal.id)).to be false
  end

  scenario 'keeps the day tiles in one column on desktop', :js do
    visit meals_path(as: user)
    page.current_window.resize_to(1200, 900)

    positions = page.all('section').map { |tile| tile.evaluate_script('this.getBoundingClientRect().top') }

    expect(positions).to eq(positions.sort.uniq)
  end

  scenario 'matches the recipe form width on desktop and mobile', :js do # rubocop:disable RSpec/ExampleLength
    [1200, 390].each do |width|
      page.current_window.resize_to(width, 900)
      visit meals_path(as: user)
      meal_width = relative_content_width('Meal Plan')
      visit new_recipe_path
      recipe_width = relative_content_width('Create your recipe')

      expect(meal_width).to be_within(0.001).of(recipe_width)
    end
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  def relative_content_width(heading)
    find('h1', text: heading).evaluate_script(<<~JS)
      (() => {
        const container = this.closest('.form-container')
        const main = container.parentElement
        const style = getComputedStyle(main)
        const width = main.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight)
        return container.getBoundingClientRect().width / width
      })()
    JS
  end
end
