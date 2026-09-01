class AddPaperTypeToPrintProofs < ActiveRecord::Migration[8.1]
  def change
    add_column :print_proofs, :paper_type, :string, null: false, default: "cream"
  end
end
