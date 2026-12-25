require 'rails_helper'

RSpec.describe Meal do
  it { is_expected.to validate_presence_of(:meal_type) }
  it { is_expected.to validate_inclusion_of(:meal_type).in_array(described_class::TYPES) }
  it { is_expected.to validate_presence_of(:date) }

  it 'allows past dates' do
    meal = build(:meal, date: Time.zone.today - 1.day)

    expect(meal).to be_valid
  end

  it 'orders meals by date and then breakfast, lunch, dinner, and snack' do
    user = create(:user)
    %w[Snack Dinner Lunch Breakfast].each { |type| create(:meal, user:, meal_type: type) }
    create(:meal, user:, meal_type: 'Breakfast', date: Time.zone.today + 1.day)

    expect(user.meals.sorted.pluck(:meal_type)).to eq(%w[Breakfast Lunch Dinner Snack Breakfast])
  end
end
