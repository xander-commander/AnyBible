class AddPrintProofOptions < ActiveRecord::Migration[8.1]
  PAPERBACK_PACKAGE_ID = "0600X0900.BW.STD.PB.060UC444.MXX".freeze

  def change
    add_column :print_proofs, :binding_type, :string, null: false, default: "paperback"
    add_column :print_proofs, :cover_color, :string, null: false, default: "navy"

    reversible do |direction|
      direction.up { execute "UPDATE print_proofs SET pod_package_id = '#{PAPERBACK_PACKAGE_ID}'" }
    end
  end
end
