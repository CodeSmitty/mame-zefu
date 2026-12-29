require 'rails_helper'

RSpec.feature 'Editing meal dishes with JavaScript', :js do
  given(:user) { create(:user) }

  scenario 'styles adding a dish like adding a meal' do # rubocop:disable RSpec/ExampleLength
    style = <<~JS
      (() => {
        const style = getComputedStyle(this)
        const icon = this.querySelector('svg').getBoundingClientRect()
        return [style.color, style.backgroundColor, style.borderTopWidth, style.fontWeight, icon.width]
      })()
    JS
    visit meals_path(as: user)
    link = first('section > a', text: 'Add meal')
    link_style = link.evaluate_script(style)
    link.hover
    link_hover_color = link.evaluate_script('getComputedStyle(this).color')

    visit new_meal_path
    button = find_button('Add dish')
    expect(button.evaluate_script(style)).to eq(link_style)
    button.hover
    expect(button.evaluate_script('getComputedStyle(this).color')).to eq(link_hover_color)
  end

  scenario 'selects a required meal type with one click' do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    visit new_meal_path(as: user)
    radios = 'input[name="meal[meal_type]"]'
    expect(page).to have_css("#{radios}[required]", count: 4, visible: :all)
    expect(page.evaluate_script("document.getElementById('meal_form').checkValidity()")).to be false
    click_button 'Save'
    expect(page).to have_current_path(new_meal_path, ignore_query: true)

    label = find('label', text: 'Dinner', exact_text: true)
    unselected_color = label.evaluate_script('getComputedStyle(this).backgroundColor')
    label.click
    expect(page).to have_checked_field('Dinner', visible: :all)
    expect(label.evaluate_script('getComputedStyle(this).backgroundColor')).not_to eq(unselected_color)
    click_button 'Save'

    expect(page).to have_text('Meal was successfully created.')
    expect(user.meals.last.meal_type).to eq('Dinner')
  end

  scenario 'keeps the edited meal type after validation fails' do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:, meal_type: 'Lunch')
    visit edit_meal_path(meal, as: user)
    expect(page).to have_checked_field('Lunch', visible: :all)
    choose 'Breakfast', allow_label_click: true
    fill_in 'Date', with: ''
    page.execute_script("document.getElementById('meal_date').required = false")
    click_button 'Save'

    expect(page).to have_text("Date can't be blank")
    expect(page).to have_checked_field('Breakfast', visible: :all)
    fill_in 'Date', with: meal.date.iso8601
    click_button 'Save'

    expect(meal.reload.meal_type).to eq('Breakfast')
  end

  scenario 'changes the meal type with the keyboard' do
    visit new_meal_path(as: user)
    choose 'Breakfast', allow_label_click: true
    find_field('Breakfast', visible: :all).send_keys(:arrow_right)

    expect(page).to have_checked_field('Lunch', visible: :all)
  end

  scenario 'keeps the date compact above meal type choices at desktop and mobile widths' do # rubocop:disable RSpec/ExampleLength
    visit new_meal_path(as: user)
    [1280, 375, 320].each do |width|
      page.current_window.resize_to(width, 700)
      expect(page.evaluate_script(<<~JS)).to be true
        (() => {
          const date = document.getElementById('meal_date').getBoundingClientRect()
          const radios = [...document.querySelectorAll('input[name="meal[meal_type]"]')]
          const labels = radios.map((radio) => document.querySelector(`label[for="${radio.id}"]`))
          const bounds = labels.map((label) => label.getBoundingClientRect())
          const segments = radios.map((radio) => radio.parentElement.getBoundingClientRect())
          return date.width === 160 &&
            bounds.every((label, index) => {
              const text = document.createRange()
              text.selectNodeContents(labels[index])
              const textBounds = text.getBoundingClientRect()
              return label.top >= date.bottom && label.left >= 0 && label.right <= innerWidth &&
                label.top === bounds[0].top && textBounds.left >= label.left && textBounds.right <= label.right &&
                (index === 0 || segments[index - 1].right === segments[index].left)
            }) &&
            document.documentElement.scrollWidth <= innerWidth
        })()
      JS
    end
    Meal::TYPES.each do |type|
      find('label', text: type, exact_text: true).click
      expect(page).to have_checked_field(type, visible: :all)
    end
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  scenario 'adds multiple manual dishes and searches for one recipe' do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    recipe = create(:recipe, user:, name: 'Roasted cauliflower')
    visit new_meal_path(as: user)
    choose 'Dinner', allow_label_click: true

    enter_dish('Rice')
    expect(find_all('[data-meal-form-target="dish"]').first)
      .to have_css('.dish-selection-icon[aria-label="Manual dish"] svg')
    %w[Beans Salad Salsa].each do |name|
      click_button 'Add dish'
      enter_dish(name)
    end
    expect(find_all('[data-meal-form-target="dish"]').last)
      .to have_css('.dish-selection-icon[aria-label="Manual dish"] svg')
    click_button 'Add dish'
    find_all('[data-meal-form-target="dish"]').last.find('.ts-control input').fill_in with: 'cauli'
    find('.ts-dropdown .option', text: recipe.name).click
    expect(find_all('[data-meal-form-target="dish"]').last).to have_css('.dish-selection-icon svg')
    click_button 'Save'

    expect(page).to have_text('Meal was successfully created.')
    expect(user.meals.last.meal_dishes.map(&:display_name)).to contain_exactly(
      'Rice', 'Beans', 'Salad', 'Salsa', recipe.name
    )
  end

  scenario 'removes existing and newly added dishes when cleared' do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    create(:meal_dish, meal:, name: 'Rice')
    create(:meal_dish, meal:, name: 'Beans')
    visit edit_meal_path(meal, as: user)

    find_all('[data-meal-form-target="dish"]').first.find('.item .remove').click
    click_button 'Add dish'
    enter_dish('Salad')
    find_all('[data-meal-form-target="dish"]').last.find('.item .remove').click
    click_button 'Save'

    expect(page).to have_text('Meal was successfully updated.')
    expect(meal.reload.meal_dishes.map(&:display_name)).to eq(['Beans'])
  end

  scenario 'replaces a selected recipe with a manual dish' do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    recipe = create(:recipe, user:, name: 'Roasted cauliflower')
    meal = create(:meal, user:)
    dish = create(:meal_dish, meal:, recipe:, name: nil)
    visit edit_meal_path(meal, as: user)

    row = find('[data-meal-form-target="dish"]')
    expect(row).to have_css('.dish-selection-icon[role="img"][aria-label="Recipe"][title="Recipe"] svg')
    row.find('.item .remove').click
    expect(row).to have_no_css('.dish-selection-icon')
    enter_dish('Roasted broccoli')
    expect(row).to have_css('.dish-selection-icon[role="img"][aria-label="Manual dish"][title="Manual dish"] svg')
    click_button 'Save'

    expect(page).to have_text('Meal was successfully updated.')
    expect(dish.reload.name).to eq('Roasted broccoli')
    expect(dish.recipe).to be_nil
  end

  scenario 'restores changed dishes from the Turbo cache after browser Back' do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    meal = create(:meal, user:)
    original = create(:recipe, user:, name: 'Original recipe')
    replacement = create(:recipe, user:, name: 'Replacement recipe')
    changed = create(:meal_dish, meal:, recipe: original, name: nil)
    cleared = create(:meal_dish, meal:, name: 'Rice')
    visit edit_meal_path(meal, as: user)
    rows = find_all('[data-meal-form-target="dish"]')
    rows.first.find('.item .remove').click
    rows.first.find('.ts-control input').fill_in with: replacement.name
    find('.ts-dropdown .option', text: replacement.name).click
    rows.last.find('.item .remove').click
    click_button 'Add dish'
    enter_dish('Beans')

    click_link 'Cancel'
    expect(page).to have_current_path(meals_path(date: meal.date))
    page.go_back

    expect(page).to have_css('.ts-wrapper', count: 3)
    rows = find_all('[data-meal-form-target="dish"]')
    expect(rows[0]).to have_css('.item', text: replacement.name)
    expect(rows[1]).to have_no_css('.item')
    expect(rows[2]).to have_css('.item', text: 'Beans')
    rows[2].find('.item .remove').click
    enter_dish('Salad')
    click_button 'Save'

    expect(page).to have_text('Meal was successfully updated.')
    expect(changed.reload.recipe).to eq(replacement)
    expect(MealDish.exists?(cleared.id)).to be false
    expect(meal.reload.meal_dishes.map(&:display_name)).to contain_exactly(replacement.name, 'Salad')
  end

  scenario 'restores a cleared dish after meal validation fails' do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    dish = create(:meal_dish, meal:, name: 'Rice')
    visit edit_meal_path(meal, as: user)
    find('.item .remove').click
    fill_in 'Date', with: ''
    page.execute_script("document.getElementById('meal_date').required = false")
    click_button 'Save'

    expect(page).to have_text("Date can't be blank")
    fill_in 'Date', with: meal.date.iso8601
    enter_dish('Beans')
    click_button 'Save'

    expect(page).to have_text('Meal was successfully updated.')
    expect(dish.reload.name).to eq('Beans')
  end

  scenario 'shows a short placeholder on narrow screens' do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    page.current_window.resize_to(320, 700)
    visit edit_meal_path(meal, as: user)
    input = find('[data-meal-form-target="dish"] .ts-control input')

    expect(input[:placeholder]).to eq('Dish name')
    expect(input.evaluate_script(<<~JS)).to be true
      (() => {
        const canvas = document.createElement('canvas')
        const context = canvas.getContext('2d')
        context.font = getComputedStyle(this).font
        return context.measureText(this.placeholder).width <= this.clientWidth
      })()
    JS
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  scenario 'distinguishes selected recipes from manual dishes' do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    meal = create(:meal, user:)
    recipe = create(:recipe, user:, name: 'Roasted cauliflower')
    create(:meal_dish, meal:, recipe:, name: nil)
    create(:meal_dish, meal:, name: 'Rice <b>plain</b>')
    visit edit_meal_path(meal, as: user)

    rows = find_all('[data-meal-form-target="dish"]')
    expect(rows[0]).to have_css('.dish-selection-icon[role="img"][aria-label="Recipe"][title="Recipe"] svg')
    expect(rows[1]).to have_css('.dish-selection-icon[role="img"][aria-label="Manual dish"][title="Manual dish"] svg')
    expect(rows[1]).to have_css('.dish-selection-icon[aria-label="Manual dish"] + .dish-selection-name')
    expect(rows[1]).to have_css('.dish-selection-name', text: 'Rice <b>plain</b>')
    expect(rows[1]).to have_no_css('.dish-selection-name b')
    rows.each do |row|
      expect(row.find('.ts-control').evaluate_script(<<~JS)).to be true
        (() => {
          const input = this.querySelector('input')
          input.focus()
          const focusedHeight = this.getBoundingClientRect().height
          const focused = this.closest('.ts-wrapper').classList.contains('focus')
          input.blur()
          return focused && focusedHeight === this.getBoundingClientRect().height
        })()
      JS
      expect(row.find('.item').evaluate_script(<<~JS)).to be true
        (() => {
          const item = getComputedStyle(this)
          const control = getComputedStyle(this.closest('.ts-control'))
          return item.color === control.color && item.borderWidth === '0px' &&
            item.backgroundColor === 'rgba(0, 0, 0, 0)'
        })()
      JS
    end
    rows[0].click_button('Move dish down')
    expect(find_all('[data-meal-form-target="dish"]')[0]).to have_css('.dish-selection-icon[aria-label="Manual dish"]')
    expect(find_all('[data-meal-form-target="dish"]')[1]).to have_css('.dish-selection-icon svg')
  end

  scenario 'places the reorder controls and recipe icon to the left at different widths' do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    recipe = create(:recipe, user:, name: 'Roasted cauliflower')
    create(:meal_dish, meal:, recipe:, name: nil)
    visit edit_meal_path(meal, as: user)
    row = find('[data-meal-form-target="dish"]')
    row.find('.dish-selection-icon')
    expect(row).to have_no_button('Remove dish')

    [1280, 320].each do |width|
      page.current_window.resize_to(width, 700)
      expect(row.evaluate_script(<<~JS)).to eq([true, true, true, true, true, true, true, true])
        (() => {
          const bounds = (selector) => this.querySelector(selector).getBoundingClientRect()
          const field = document.getElementById('meal_name').getBoundingClientRect()
          const control = bounds('[data-meal-form-target="reorderControls"]')
          const input = bounds('.ts-control')
          return [
            control.right <= input.left && control.left >= 0,
            bounds('.dish-selection-icon').right <= bounds('.dish-selection-name').left,
            control.height <= input.height,
            input.width >= 180,
            Math.abs(input.left - field.left) < 1,
            Math.abs(input.right - field.right) < 1,
            Math.abs((control.top + control.bottom - input.top - input.bottom) / 2) < 1,
            document.documentElement.scrollWidth <= window.innerWidth
          ]
        })()
      JS
    end
    click_button 'Add dish'
    added_row = find_all('[data-meal-form-target="dish"]').last
    expect(added_row.find('.ts-control').evaluate_script(<<~JS)).to be true
      (() => {
        const input = this.getBoundingClientRect()
        const field = document.getElementById('meal_name').getBoundingClientRect()
        return Math.abs(input.left - field.left) < 1 && Math.abs(input.right - field.right) < 1
      })()
    JS
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  scenario 'keeps enabled and disabled reorder controls visible' do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    %w[Rice Beans].each { |name| create(:meal_dish, meal:, name:) }
    visit edit_meal_path(meal, as: user)
    row = find_all('[data-meal-form-target="dish"]').first

    [1280, 320].each do |width|
      page.current_window.resize_to(width, 700)
      expect(row.evaluate_script(<<~JS)).to eq([true, true])
        (() => {
          this.scrollIntoView({ block: 'center' })
          const context = document.createElement('canvas').getContext('2d')
          const rgb = (color) => {
            context.fillStyle = color
            context.fillRect(0, 0, 1, 1)
            return [...context.getImageData(0, 0, 1, 1).data].slice(0, 3)
          }
          const background = rgb(getComputedStyle(document.body).backgroundColor)
          const luminance = (color) => color.reduce((sum, component, index) => {
            const value = component / 255
            const linear = value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4
            return sum + linear * [0.2126, 0.7152, 0.0722][index]
          }, 0)
          return [...this.querySelectorAll('[data-meal-form-target="reorderControls"] button')].map((button) => {
            const bounds = button.getBoundingClientRect()
            const target = document.elementFromPoint((bounds.left + bounds.right) / 2, (bounds.top + bounds.bottom) / 2)
            const opacity = Number(getComputedStyle(button).opacity)
            const foreground = rgb(getComputedStyle(button.querySelector('svg')).stroke)
              .map((value, index) => value * opacity + background[index] * (1 - opacity))
            const contrast = (luminance(background) + 0.05) / (luminance(foreground) + 0.05)
            return button.contains(target) && contrast >= 3
          })
        })()
      JS
    end
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  scenario 'reorders existing and newly added dishes and saves the order' do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    meal = create(:meal, user:)
    create(:meal_dish, meal:, name: 'Rice')
    create(:meal_dish, meal:, name: 'Beans')
    visit edit_meal_path(meal, as: user)

    click_button 'Add dish'
    enter_dish('Salad')
    find_all('[data-meal-form-target="dish"]').last.click_button('Move dish up')
    expect(find_all('[data-meal-form-target="dish"]')[1]).to have_css('.item', text: 'Salad')
    find_all('[data-meal-form-target="dish"]').first.find_button('Move dish down').send_keys(:enter)
    expect(find_all('[data-meal-form-target="dish"]')[1]).to have_css('button:focus[aria-label="Move dish down"]')
    expect(find_all('[data-meal-form-target="dish"]').first).to have_button('Move dish up', disabled: true)
    expect(find_all('[data-meal-form-target="dish"]').last).to have_button('Move dish down', disabled: true)
    click_button 'Save'

    expect(page).to have_text('Meal was successfully updated.')
    expect(meal.reload.meal_dishes.map(&:display_name)).to eq(%w[Salad Rice Beans])
  end

  scenario 'reorders dishes around a removed dish' do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    %w[Rice Beans Salad].each { |name| create(:meal_dish, meal:, name:) }
    visit edit_meal_path(meal, as: user)

    find_all('[data-meal-form-target="dish"]')[1].find('.item .remove').click
    find_all('[data-meal-form-target="dish"]').last.click_button('Move dish up')
    find_all('[data-meal-form-target="dish"]')[1].click_button('Move dish up')
    expect(find_all('[data-meal-form-target="dish"]').first).to have_css('button:focus[aria-label="Move dish down"]')
    click_button 'Save'

    expect(page).to have_text('Meal was successfully updated.')
    expect(meal.reload.meal_dishes.map(&:display_name)).to eq(%w[Salad Rice])
  end

  scenario 'keeps form actions fixed without covering dishes on mobile' do # rubocop:disable RSpec/ExampleLength
    meal = create(:meal, user:)
    6.times { |index| create(:meal_dish, meal:, name: "Dish #{index}") }
    page.current_window.resize_to(320, 700)

    [new_meal_path(as: user), edit_meal_path(meal, as: user)].each do |path|
      visit path
      expect(page.evaluate_script(<<~JS)).to eq([true, true, true])
        (() => {
          const bar = document.querySelector('button[form="meal_form"]').parentElement
          window.scrollTo(0, document.documentElement.scrollHeight)
          const add = document.querySelector('[data-action="meal-form#add"]').getBoundingClientRect()
          return [
            getComputedStyle(bar).position === 'fixed',
            Math.abs(bar.getBoundingClientRect().bottom - document.documentElement.clientHeight) < 1,
            add.bottom <= bar.getBoundingClientRect().top
          ]
        })()
      JS
      click_button 'Add dish'
    end
    page.current_window.resize_to(1200, 700)
    expect(find_button('Save').evaluate_script('getComputedStyle(this.parentElement).position')).to eq('static')
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  scenario 'saves, cancels and deletes meals using the mobile action bar' do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    page.current_window.resize_to(320, 700)
    visit new_meal_path(as: user)
    choose 'Dinner', allow_label_click: true
    click_button 'Save'
    expect(page).to have_text('Meal was successfully created.')

    meal = user.meals.last
    visit edit_meal_path(meal)
    fill_in 'Menu name (optional)', with: 'Updated dinner'
    click_button 'Save'
    expect(page).to have_text('Meal was successfully updated.')
    expect(meal.reload.name).to eq('Updated dinner')

    visit edit_meal_path(meal)
    click_link 'Cancel'
    expect(page).to have_current_path(meals_path(date: meal.date))

    visit edit_meal_path(meal)
    accept_confirm('Delete this meal?') { click_button 'Delete' }
    expect(page).to have_text('Meal was successfully removed.')
    expect(Meal.exists?(meal.id)).to be false
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  def enter_dish(name)
    row = find_all('[data-meal-form-target="dish"]').last
    input = row.find('.ts-control input')
    row.find('.ts-control').click
    type_dish_name(row, input, name)
    row.find('.ts-dropdown .create', text: name)
    input.send_keys(:enter)
    expect(row).to have_css('.item', text: name)
  end

  def type_dish_name(row, input, name)
    input.fill_in with: name
    return if row.has_css?('.ts-dropdown .create', text: name, wait: 2)

    input.fill_in with: ''
    input.fill_in with: name
  end
end
