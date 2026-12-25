class MealDish < ApplicationRecord
  belongs_to :meal
  belongs_to :recipe, optional: true

  before_validation :assign_position, on: :create
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :validate_name_or_recipe
  validate :recipe_belongs_to_meal_user
  validate :validate_selection

  def display_name
    name.presence || recipe&.name
  end

  def selection
    return @selection if defined?(@selection)
    return "name:#{name}" if name.present?
    return "recipe:#{recipe_id}" if recipe_id.present?

    ''
  end

  def selection=(value) # rubocop:disable Metrics/MethodLength
    @selection = value.to_s
    @invalid_selection = false
    self.name = nil
    self.recipe_id = nil
    case @selection
    when /\Arecipe:(\d+)\z/
      self.recipe_id = Regexp.last_match(1)
    when /\Aname:(.+)\z/m
      self.name = Regexp.last_match(1)
    when ''
      nil
    else
      @invalid_selection = true
    end
  end

  private

  def assign_position # rubocop:disable Metrics/AbcSize
    return if position.present? || meal.blank?

    positions = meal.association(:meal_dishes).target.reject(&:marked_for_destruction?).filter_map(&:position)
    positions << meal.meal_dishes.maximum(:position) if meal.persisted?
    self.position = (positions.compact.max || -1) + 1
  end

  def validate_selection
    errors.add(:base, 'Choose a valid dish') if @invalid_selection
  end

  def validate_name_or_recipe
    errors.add(:base, 'A dish needs a name or recipe') unless name.present? || recipe.present?
    errors.add(:base, 'Choose either a dish name or a recipe') if name.present? && recipe_id.present?
  end

  def recipe_belongs_to_meal_user
    return if recipe.blank? || meal.blank?
    return if recipe.user_id == meal.user_id

    errors.add(:recipe, 'must belong to you')
  end
end
