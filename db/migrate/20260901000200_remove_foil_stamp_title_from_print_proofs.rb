class RemoveFoilStampTitleFromPrintProofs < ActiveRecord::Migration[8.1]
  def change
    remove_column :print_proofs, :foil_stamp_title, :string, null: false, default: ""
  end
end
