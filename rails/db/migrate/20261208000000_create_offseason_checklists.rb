class CreateOffseasonChecklists < ActiveRecord::Migration[8.1]
  def change
    create_table :offseasons do |t|
      t.references :outgoing_season, type: :integer, null: false, foreign_key: { to_table: :seasons }, index: { unique: true }
      t.references :incoming_season, type: :integer, null: false, foreign_key: { to_table: :seasons }, index: { unique: true }
      t.string :status, null: false, default: "draft"
      t.datetime :opens_at, null: false
      t.datetime :closes_at, null: false
      t.timestamps
    end
    add_check_constraint :offseasons, "outgoing_season_id <> incoming_season_id", name: "offseasons_distinct_seasons"
    add_check_constraint :offseasons, "opens_at < closes_at", name: "offseasons_valid_window"
    add_check_constraint :offseasons, "status IN ('draft', 'open', 'closed')", name: "offseasons_valid_status"

    create_table :offseason_options do |t|
      t.references :offseason, null: false, foreign_key: true
      t.references :team, type: :integer, null: false, foreign_key: true
      # Historical identifier, not an FK: later contract deletion must not erase owner intent.
      t.integer :contract_id, null: false
      t.string :action_type, null: false
      t.jsonb :contract_snapshot, null: false
      t.timestamps
    end
    add_index :offseason_options, [:offseason_id, :contract_id, :action_type], unique: true, name: "index_offseason_options_on_contract_and_action"
    add_check_constraint :offseason_options, "action_type IN ('buyout', 'promote', 'renew', 'franchise', 'drop')", name: "offseason_options_valid_action"

    create_table :offseason_submissions do |t|
      t.references :offseason, null: false, foreign_key: true
      t.references :team, type: :integer, null: false, foreign_key: true
      t.references :submitted_by, type: :integer, foreign_key: { to_table: :users, on_delete: :nullify }
      t.integer :version, null: false
      t.string :status, null: false
      t.text :feedback, null: false, default: ""
      t.datetime :submitted_at
      t.timestamps
    end
    add_index :offseason_submissions, [:offseason_id, :team_id, :version], unique: true, name: "index_offseason_submissions_on_team_version"
    add_check_constraint :offseason_submissions, "version > 0", name: "offseason_submissions_positive_version"
    add_check_constraint :offseason_submissions, "(status = 'draft' AND submitted_at IS NULL) OR (status = 'submitted' AND submitted_at IS NOT NULL)", name: "offseason_submissions_valid_status"

    create_table :offseason_actions do |t|
      t.references :offseason_submission, null: false, foreign_key: true
      t.references :offseason_option, null: false, foreign_key: true
      t.timestamps
    end
    add_index :offseason_actions, [:offseason_submission_id, :offseason_option_id], unique: true, name: "index_offseason_actions_on_submission_option"
  end
end
