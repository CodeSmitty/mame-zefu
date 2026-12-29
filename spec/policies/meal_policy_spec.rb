require 'rails_helper'

RSpec.describe MealPolicy do
  let(:user) { create(:user) }
  let(:meal) { create(:meal, user:) }

  permissions :update?, :destroy? do
    it 'allows the owner' do
      expect(described_class).to permit(user, meal)
    end
  end

  it 'scopes meals to the signed-in user' do
    other_meal = create(:meal)

    expect(Pundit.policy_scope(user, Meal)).to contain_exactly(meal)
    expect(Pundit.policy_scope(user, Meal)).not_to include(other_meal)
  end
end
