class AddFoilStampOptionsToPrintProofs < ActiveRecord::Migration[8.1]
  def up
    add_column :print_proofs, :foil_color, :string, null: false, default: "gold"
    add_column :print_proofs, :foil_stamp_title, :string, null: false, default: ""
    add_column :print_proofs, :foil_stamp_author, :string, null: false, default: ""

    execute <<~SQL.squish
      UPDATE print_proofs
      SET pod_package_id = LEFT(pod_package_id, LENGTH(pod_package_id) - 1) || 'G'
      WHERE binding_type = 'linen_wrap'
    SQL
  end

  def down
    remove_column :print_proofs, :foil_stamp_author
    remove_column :print_proofs, :foil_stamp_title
    remove_column :print_proofs, :foil_color
  end
end
