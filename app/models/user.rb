class User < ApplicationRecord
  include Clearance::User

  has_many :recipes, dependent: :destroy
  has_many :categories, dependent: :destroy
  has_many :meals, dependent: :destroy

  def flipper_id
    email
  end
end
