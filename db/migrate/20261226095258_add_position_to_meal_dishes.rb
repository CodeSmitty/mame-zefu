class AddPositionToMealDishes < ActiveRecord::Migration[8.1]
  def change
    add_column :meal_dishes, :position, :integer, null: false, default: 0 # rubocop:disable Rails/BulkChangeTable
    change_column_default :meal_dishes, :position, from: 0, to: nil
    add_index :meal_dishes, %i[meal_id position]
  end
end
