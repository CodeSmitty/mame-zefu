require 'rails_helper'

RSpec.feature 'User sorts recipes', :js do
  given(:user) { create(:user) }

  background do
    create(:recipe, user: user, name: 'Apple pie', updated_at: 1.day.ago)
    create(:recipe, user: user, name: 'Zucchini bread')
  end

  scenario 'toggles the sort order with one click and remembers it' do # rubocop:disable RSpec/ExampleLength
    visit recipes_path(as: user)
    find('.ts-control input')

    find('label', text: 'A–Z').click
    expect(page).to have_css('#recipes div:first-child a', text: 'Zucchini bread')

    visit recipes_path
    expect(page).to have_css('#recipes div:first-child a', text: 'Zucchini bread')

    find('label', text: 'Recent').click
    expect(page).to have_css('#recipes div:first-child a', text: 'Apple pie')
  end
end
