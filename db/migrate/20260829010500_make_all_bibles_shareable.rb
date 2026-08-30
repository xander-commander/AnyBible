class MakeAllBiblesShareable < ActiveRecord::Migration[8.1]
  def up
    change_column_default :bibles, :public, from: false, to: true
  end

  def down
    change_column_default :bibles, :public, from: true, to: false
  end
end
