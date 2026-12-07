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

ActiveRecord::Schema[8.1].define(version: 2026_12_08_000000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_stat_statements"

  create_table "bids", id: :serial, force: :cascade do |t|
    t.decimal "annual_amount"
    t.integer "contract_id"
    t.datetime "created_at", precision: nil, null: false
    t.integer "first_season_id"
    t.integer "free_agency_period_id"
    t.boolean "is_active", default: true, null: false
    t.boolean "is_leading", default: false, null: false
    t.integer "last_season_id"
    t.integer "number_of_years"
    t.integer "player_id"
    t.integer "team_id"
    t.datetime "updated_at", precision: nil, null: false
    t.index ["first_season_id"], name: "index_bids_on_first_season_id"
    t.index ["free_agency_period_id", "team_id", "is_active"], name: "index_bids_on_period_team_active"
    t.index ["free_agency_period_id"], name: "index_bids_on_free_agency_period_id"
    t.index ["last_season_id"], name: "index_bids_on_last_season_id"
    t.index ["player_id", "is_active"], name: "index_bids_on_player_id_and_is_active"
    t.index ["player_id"], name: "index_bids_on_player_id"
    t.index ["team_id"], name: "index_bids_on_team_id"
  end

  create_table "contracts", id: :serial, force: :cascade do |t|
    t.boolean "active", default: true
    t.decimal "amount"
    t.integer "bid_id"
    t.datetime "created_at", precision: nil, null: false
    t.integer "final_year"
    t.integer "first_season_id"
    t.boolean "franchise"
    t.integer "last_season_id"
    t.integer "player_id"
    t.boolean "summer"
    t.integer "team_id"
    t.datetime "updated_at", precision: nil, null: false
    t.index ["active"], name: "index_contracts_on_active"
    t.index ["bid_id"], name: "index_contracts_on_bid_id"
    t.index ["first_season_id", "last_season_id"], name: "index_contracts_on_first_season_id_and_last_season_id"
    t.index ["first_season_id"], name: "index_contracts_on_first_season_id"
    t.index ["last_season_id"], name: "index_contracts_on_last_season_id"
    t.index ["player_id", "active"], name: "index_contracts_on_player_id_and_active"
    t.index ["player_id"], name: "index_contracts_on_player_id"
    t.index ["team_id"], name: "index_contracts_on_team_id"
  end

  create_table "contracts_trades", force: :cascade do |t|
    t.integer "contract_id"
    t.datetime "created_at", null: false
    t.integer "trade_id"
    t.datetime "updated_at", null: false
    t.index ["contract_id"], name: "index_contracts_trades_on_contract_id"
    t.index ["trade_id", "contract_id"], name: "index_contracts_trades_on_trade_id_and_contract_id", unique: true
    t.index ["trade_id"], name: "index_contracts_trades_on_trade_id"
  end

  create_table "free_agency_periods", id: :serial, force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.datetime "end_date", precision: nil
    t.boolean "is_active", default: false
    t.integer "max_bids_for_team", default: 7
    t.integer "max_contract_length", default: 5
    t.integer "season_id"
    t.datetime "start_date", precision: nil
    t.datetime "updated_at", precision: nil, null: false
    t.index ["is_active"], name: "index_free_agency_periods_on_is_active"
    t.index ["season_id"], name: "index_free_agency_periods_on_season_id"
  end

  create_table "jwt_denylist", id: :serial, force: :cascade do |t|
    t.datetime "exp", precision: nil, null: false
    t.string "jti", null: false
    t.index ["exp"], name: "index_jwt_denylist_on_exp"
    t.index ["jti"], name: "index_jwt_denylist_on_jti"
  end

  create_table "offseason_actions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "offseason_option_id", null: false
    t.bigint "offseason_submission_id", null: false
    t.datetime "updated_at", null: false
    t.index ["offseason_option_id"], name: "index_offseason_actions_on_offseason_option_id"
    t.index ["offseason_submission_id", "offseason_option_id"], name: "index_offseason_actions_on_submission_option", unique: true
    t.index ["offseason_submission_id"], name: "index_offseason_actions_on_offseason_submission_id"
  end

  create_table "offseason_options", force: :cascade do |t|
    t.string "action_type", null: false
    t.integer "contract_id", null: false
    t.jsonb "contract_snapshot", null: false
    t.datetime "created_at", null: false
    t.bigint "offseason_id", null: false
    t.integer "team_id", null: false
    t.datetime "updated_at", null: false
    t.index ["offseason_id", "contract_id", "action_type"], name: "index_offseason_options_on_contract_and_action", unique: true
    t.index ["offseason_id"], name: "index_offseason_options_on_offseason_id"
    t.index ["team_id"], name: "index_offseason_options_on_team_id"
    t.check_constraint "action_type IN ('buyout', 'promote', 'renew', 'franchise', 'drop')", name: "offseason_options_valid_action"
  end

  create_table "offseason_submissions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "feedback", default: "", null: false
    t.bigint "offseason_id", null: false
    t.string "status", null: false
    t.datetime "submitted_at"
    t.integer "submitted_by_id"
    t.integer "team_id", null: false
    t.datetime "updated_at", null: false
    t.integer "version", null: false
    t.index ["offseason_id", "team_id", "version"], name: "index_offseason_submissions_on_team_version", unique: true
    t.index ["offseason_id"], name: "index_offseason_submissions_on_offseason_id"
    t.index ["submitted_by_id"], name: "index_offseason_submissions_on_submitted_by_id"
    t.index ["team_id"], name: "index_offseason_submissions_on_team_id"
    t.check_constraint "version > 0", name: "offseason_submissions_positive_version"
    t.check_constraint "(status = 'draft' AND submitted_at IS NULL) OR (status = 'submitted' AND submitted_at IS NOT NULL)", name: "offseason_submissions_valid_status"
  end

  create_table "offseasons", force: :cascade do |t|
    t.datetime "closes_at", null: false
    t.datetime "created_at", null: false
    t.integer "incoming_season_id", null: false
    t.datetime "opens_at", null: false
    t.integer "outgoing_season_id", null: false
    t.string "status", default: "draft", null: false
    t.datetime "updated_at", null: false
    t.index ["incoming_season_id"], name: "index_offseasons_on_incoming_season_id", unique: true
    t.index ["outgoing_season_id"], name: "index_offseasons_on_outgoing_season_id", unique: true
    t.check_constraint "outgoing_season_id <> incoming_season_id", name: "offseasons_distinct_seasons"
    t.check_constraint "status IN ('draft', 'open', 'closed')", name: "offseasons_valid_status"
    t.check_constraint "opens_at < closes_at", name: "offseasons_valid_window"
  end

  create_table "players", id: :serial, force: :cascade do |t|
    t.string "bbref_minors"
    t.string "bbrefid"
    t.datetime "created_at", precision: nil, null: false
    t.boolean "is_free_agent", default: false, null: false
    t.string "name"
    t.text "positions", default: [], array: true
    t.datetime "updated_at", precision: nil, null: false
    t.index ["bbrefid"], name: "index_players_on_bbrefid"
    t.index ["is_free_agent"], name: "index_players_on_is_free_agent"
    t.index ["name"], name: "index_players_on_name"
    t.index ["positions"], name: "index_players_on_positions", using: :gin
  end

  create_table "seasons", id: :serial, force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.datetime "end_date", precision: nil
    t.boolean "is_active"
    t.boolean "is_finished", default: false
    t.string "name"
    t.bigint "next_season_id"
    t.bigint "previous_season_id"
    t.datetime "start_date", precision: nil
    t.integer "target_stat_year"
    t.datetime "updated_at", precision: nil, null: false
    t.index ["is_active"], name: "index_seasons_on_is_active"
  end

  create_table "team_emails", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.boolean "primary", default: false, null: false
    t.boolean "receive_trade_notifications", default: true, null: false
    t.bigint "team_id", null: false
    t.datetime "updated_at", null: false
    t.index ["team_id", "email"], name: "index_team_emails_on_team_id_and_email", unique: true
    t.index ["team_id"], name: "index_team_emails_on_team_id"
  end

  create_table "teams", id: :serial, force: :cascade do |t|
    t.decimal "budget"
    t.string "comment"
    t.datetime "created_at", precision: nil, null: false
    t.string "name"
    t.string "stadium"
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "trades", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "from_cash_amount", default: 0, null: false
    t.integer "from_team_id", null: false
    t.string "note"
    t.integer "status", default: 0, null: false
    t.integer "to_cash_amount", default: 0, null: false
    t.integer "to_team_id", null: false
    t.datetime "updated_at", null: false
    t.index ["from_team_id"], name: "index_trades_on_from_team_id"
    t.index ["status", "from_team_id"], name: "index_trades_on_status_and_from_team_id"
    t.index ["status", "to_team_id"], name: "index_trades_on_status_and_to_team_id"
    t.index ["status"], name: "index_trades_on_status"
    t.index ["to_team_id"], name: "index_trades_on_to_team_id"
  end

  create_table "users", id: :serial, force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.datetime "current_sign_in_at", precision: nil
    t.inet "current_sign_in_ip"
    t.string "encrypted_password", default: "", null: false
    t.boolean "is_admin", default: false, null: false
    t.datetime "last_sign_in_at", precision: nil
    t.inet "last_sign_in_ip"
    t.string "name"
    t.datetime "remember_created_at", precision: nil
    t.datetime "reset_password_sent_at", precision: nil
    t.string "reset_password_token"
    t.integer "sign_in_count", default: 0, null: false
    t.integer "team_id"
    t.datetime "updated_at", precision: nil, null: false
    t.string "username", default: "", null: false
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["team_id"], name: "index_users_on_team_id"
    t.index ["username"], name: "index_users_on_username", unique: true
  end

  add_foreign_key "bids", "free_agency_periods"
  add_foreign_key "contracts", "bids"
  add_foreign_key "contracts", "players"
  add_foreign_key "contracts", "teams"
  add_foreign_key "free_agency_periods", "seasons"
  add_foreign_key "offseason_actions", "offseason_options"
  add_foreign_key "offseason_actions", "offseason_submissions"
  add_foreign_key "offseason_options", "offseasons"
  add_foreign_key "offseason_options", "teams"
  add_foreign_key "offseason_submissions", "offseasons"
  add_foreign_key "offseason_submissions", "teams"
  add_foreign_key "offseason_submissions", "users", column: "submitted_by_id", on_delete: :nullify
  add_foreign_key "offseasons", "seasons", column: "incoming_season_id"
  add_foreign_key "offseasons", "seasons", column: "outgoing_season_id"
  add_foreign_key "team_emails", "teams"
  add_foreign_key "users", "teams", on_delete: :nullify
end
