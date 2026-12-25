class CreateMeals < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/MethodLength
    create_table :meals do |t|
      t.references :user, null: false, foreign_key: true
      t.date :date, null: false
      t.string :name
      t.string :meal_type

      t.timestamps
    end

    add_index :meals, %i[user_id date]

    create_table :meal_dishes do |t|
      t.references :meal, null: false, foreign_key: true
      t.references :recipe, null: true, foreign_key: { on_delete: :nullify }
      t.string :name

      t.timestamps
    end
  end
end
