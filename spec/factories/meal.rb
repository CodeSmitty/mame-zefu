FactoryBot.define do
  factory :meal do
    user
    date { Time.zone.today }
    meal_type { "Dinner" }
  end
end
