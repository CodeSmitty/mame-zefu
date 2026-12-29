require 'administrate/base_dashboard'

class MealDashboard < Administrate::BaseDashboard
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    date: Field::Date,
    meal_type: Field::String,
    name: Field::String,
    user: Field::BelongsTo,
    meal_dishes: MealDishesField,
    created_at: Field::DateTime,
    updated_at: Field::DateTime
  }.freeze

  COLLECTION_ATTRIBUTES = %i[
    id
    date
    meal_type
    name
    user
    created_at
  ].freeze

  SHOW_PAGE_ATTRIBUTES = %i[
    id
    date
    meal_type
    name
    user
    meal_dishes
    created_at
    updated_at
  ].freeze

  FORM_ATTRIBUTES = [].freeze
  COLLECTION_FILTERS = {}.freeze

  def display_resource(meal)
    meal.name.presence || "#{meal.meal_type} - #{meal.date}"
  end
end
