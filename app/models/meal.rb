class Meal < ApplicationRecord
  TYPES = %w[Breakfast Lunch Dinner Snack].freeze

  belongs_to :user
  has_many :meal_dishes, -> { order(:position, :created_at, :id) }, dependent: :destroy, inverse_of: :meal
  accepts_nested_attributes_for :meal_dishes,
                                allow_destroy: true,
                                reject_if: lambda { |attributes|
                                  attributes['id'].blank? && attributes['selection'].blank? &&
                                    attributes['name'].blank? && attributes['recipe_id'].blank?
                                }

  validates :date, presence: true
  validates :meal_type, presence: true, inclusion: { in: TYPES }

  scope :sorted, -> { order(:date).in_order_of(:meal_type, TYPES, filter: false).order(:created_at, :id) }
end
