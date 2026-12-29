require 'rails_helper'

RSpec.describe MealDish do
  it 'appends a new dish after the existing ordered dishes' do
    meal = create(:meal)
    create(:meal_dish, meal:, name: 'First', position: 4)
    dish = create(:meal_dish, meal:, name: 'Second')

    expect(dish.position).to eq(5)
  end

  it 'rejects negative positions' do
    dish = build(:meal_dish, position: -1)

    expect(dish).not_to be_valid
  end

  it 'uses a linked recipe name until given an override' do
    recipe = create(:recipe, name: 'Tacos')
    dish = build(:meal_dish, meal: build(:meal, user: recipe.user), recipe:, name: nil)

    expect(dish.display_name).to eq 'Tacos'
  end

  it 'rejects a name and a recipe together' do
    recipe = create(:recipe, name: 'Tacos')
    dish = build(:meal_dish, meal: build(:meal, user: recipe.user), recipe:, name: 'Tuesday dinner')

    expect(dish).not_to be_valid
  end

  it 'rejects recipes owned by another user' do
    owner = create(:user)
    other_user = create(:user)
    dish = build(:meal_dish, meal: build(:meal, user: owner), recipe: create(:recipe, user: other_user), name: nil)

    expect(dish).not_to be_valid
    expect(dish.errors[:recipe]).to include('must belong to you')
  end

  it 'retains the recipe name when the recipe is deleted' do # rubocop:disable RSpec/ExampleLength
    user = create(:user)
    recipe = create(:recipe, user:, name: 'Tacos')
    dish = create(:meal_dish, meal: create(:meal, user:), recipe:, name: nil)

    recipe.destroy!

    expect(dish.reload.name).to eq 'Tacos'
    expect(dish.recipe).to be_nil
  end
end
