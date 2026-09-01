class AddCoverFinishToPrintProofs < ActiveRecord::Migration[8.1]
  def change
    add_column :print_proofs, :cover_finish, :string, null: false, default: "matte"
  end
end
