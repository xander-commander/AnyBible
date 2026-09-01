# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_09_01_000000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "bible_books", force: :cascade do |t|
    t.bigint "bible_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.bigint "library_text_id"
    t.integer "position", default: 0, null: false
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.string "version"
    t.index ["bible_id", "library_text_id"], name: "index_bible_books_on_bible_id_and_library_text_id", unique: true, where: "(library_text_id IS NOT NULL)"
    t.index ["bible_id", "position"], name: "index_bible_books_on_bible_id_and_position"
    t.index ["bible_id"], name: "index_bible_books_on_bible_id"
    t.index ["library_text_id"], name: "index_bible_books_on_library_text_id"
  end

  create_table "bible_versions", force: :cascade do |t|
    t.string "abbreviation"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.text "notes"
    t.integer "position", default: 0, null: false
    t.string "status", default: "in_progress", null: false
    t.datetime "updated_at", null: false
    t.bigint "uploaded_by_id"
    t.index ["name"], name: "index_bible_versions_on_name", unique: true
    t.index ["position", "name"], name: "index_bible_versions_on_position_and_name"
    t.index ["uploaded_by_id"], name: "index_bible_versions_on_uploaded_by_id"
  end

  create_table "bibles", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description"
    t.bigint "forked_from_id"
    t.boolean "public", default: true, null: false
    t.string "slug", null: false
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["forked_from_id"], name: "index_bibles_on_forked_from_id"
    t.index ["public", "updated_at"], name: "index_bibles_on_public_and_updated_at"
    t.index ["slug"], name: "index_bibles_on_slug", unique: true
    t.index ["user_id"], name: "index_bibles_on_user_id"
  end

  create_table "digital_purchases", force: :cascade do |t|
    t.bigint "bible_id", null: false
    t.integer "charged_total_cents"
    t.datetime "created_at", null: false
    t.string "currency", default: "USD", null: false
    t.string "file_type", null: false
    t.datetime "paid_at"
    t.integer "price_cents", null: false
    t.string "status", default: "pending", null: false
    t.string "stripe_checkout_session_id"
    t.string "stripe_payment_intent_id"
    t.integer "stripe_tax_cents"
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["bible_id"], name: "index_digital_purchases_on_bible_id"
    t.index ["stripe_checkout_session_id"], name: "index_digital_purchases_on_stripe_checkout_session_id", unique: true
    t.index ["user_id", "bible_id", "file_type"], name: "index_digital_purchases_on_user_id_and_bible_id_and_file_type", unique: true
    t.index ["user_id"], name: "index_digital_purchases_on_user_id"
  end

  create_table "feedbacks", force: :cascade do |t|
    t.text "admin_response"
    t.integer "category", default: 1, null: false
    t.datetime "created_at", null: false
    t.text "message", null: false
    t.integer "status", default: 0, null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["category"], name: "index_feedbacks_on_category"
    t.index ["status"], name: "index_feedbacks_on_status"
    t.index ["user_id"], name: "index_feedbacks_on_user_id"
  end

  create_table "library_texts", force: :cascade do |t|
    t.bigint "bible_version_id"
    t.string "collection", null: false
    t.datetime "created_at", null: false
    t.text "formatted_text"
    t.text "notes"
    t.integer "position", default: 0, null: false
    t.string "status", default: "in_progress", null: false
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.bigint "uploaded_by_id"
    t.string "version"
    t.index ["bible_version_id"], name: "index_library_texts_on_bible_version_id"
    t.index ["collection", "position"], name: "index_library_texts_on_collection_and_position"
    t.index ["collection", "title"], name: "index_library_texts_on_collection_and_title"
    t.index ["uploaded_by_id"], name: "index_library_texts_on_uploaded_by_id"
  end

  create_table "print_proofs", force: :cascade do |t|
    t.datetime "approved_at"
    t.bigint "bible_id", null: false
    t.string "binding_type", default: "paperback", null: false
    t.integer "charged_total_cents"
    t.string "cover_color", default: "navy", null: false
    t.string "cover_finish", default: "matte", null: false
    t.datetime "created_at", null: false
    t.string "currency"
    t.string "foil_color", default: "gold", null: false
    t.string "foil_stamp_author", default: "", null: false
    t.string "foil_stamp_title", default: "", null: false
    t.text "fulfillment_error"
    t.integer "lulu_cost_cents"
    t.integer "lulu_print_cost_cents"
    t.bigint "lulu_print_job_id"
    t.integer "marked_up_print_price_cents"
    t.decimal "markup_percent", precision: 7, scale: 3
    t.integer "page_count", null: false
    t.datetime "paid_at"
    t.string "paper_type", default: "cream", null: false
    t.string "pod_package_id", null: false
    t.jsonb "quoted_cost", default: {}, null: false
    t.integer "retail_price_cents"
    t.jsonb "shipping_address", default: {}, null: false
    t.integer "shipping_and_fees_cents"
    t.string "status", default: "draft", null: false
    t.string "stripe_checkout_session_id"
    t.string "stripe_customer_id"
    t.string "stripe_payment_intent_id"
    t.integer "stripe_tax_cents"
    t.datetime "updated_at", null: false
    t.index ["bible_id"], name: "index_print_proofs_on_bible_id", unique: true
    t.index ["stripe_checkout_session_id"], name: "index_print_proofs_on_stripe_checkout_session_id", unique: true
  end

  create_table "site_settings", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "human_verification_required", default: false, null: false
    t.datetime "updated_at", null: false
  end

  create_table "users", force: :cascade do |t|
    t.boolean "admin", default: false, null: false
    t.datetime "created_at", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "full_name", default: "", null: false
    t.datetime "privacy_accepted_at"
    t.string "privacy_version"
    t.datetime "remember_created_at"
    t.datetime "reset_password_sent_at"
    t.string "reset_password_token"
    t.datetime "terms_accepted_at"
    t.string "terms_version"
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "bible_books", "bibles"
  add_foreign_key "bible_books", "library_texts"
  add_foreign_key "bible_versions", "users", column: "uploaded_by_id"
  add_foreign_key "bibles", "bibles", column: "forked_from_id"
  add_foreign_key "bibles", "users"
  add_foreign_key "digital_purchases", "bibles"
  add_foreign_key "digital_purchases", "users"
  add_foreign_key "feedbacks", "users"
  add_foreign_key "library_texts", "bible_versions"
  add_foreign_key "library_texts", "users", column: "uploaded_by_id"
  add_foreign_key "print_proofs", "bibles"
end
