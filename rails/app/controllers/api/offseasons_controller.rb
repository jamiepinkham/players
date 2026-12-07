module Api
  class OffseasonsController < ApplicationController
    skip_before_action :verify_authenticity_token
    before_action :authenticate_user_from_jwt!
    before_action :require_admin!
    before_action :load_offseason, only: %i[show add_option remove_option transition]

    rescue_from ActiveRecord::RecordNotFound do
      render json: { error: "Record not found" }, status: :not_found
    end
    rescue_from ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique, Offseasons::Configure::Error do |e|
      render json: { error: e.message }, status: :unprocessable_entity
    end

    def index
      render json: {
        offseasons: Offseason.order(opens_at: :desc).map { |offseason| summary(offseason) },
        seasons: Season.order(:start_date).as_json(only: %i[id name next_season_id previous_season_id]),
        teams: Team.order(:name).as_json(only: %i[id name])
      }
    end

    def create
      offseason = Offseason.create!(params.require(:offseason).permit(:outgoing_season_id, :incoming_season_id, :opens_at, :closes_at))
      render json: summary(offseason), status: :created
    end

    def show
      submissions = @offseason.offseason_submissions.includes(:team, offseason_actions: :offseason_option).order(version: :desc)
      teams = Team.order(:name).map do |team|
        versions = submissions.select { |submission| submission.team_id == team.id }
        {
          id: team.id, name: team.name, latest: versions.first && submission_json(versions.first),
          current: versions.find { |submission| submission.status == "submitted" }&.then { |submission| submission_json(submission) },
          history: versions.map { |submission| submission_json(submission) }
        }
      end
      render json: summary(@offseason).merge(teams: teams, options: @offseason.offseason_options.order(:id))
    end

    def contracts
      team = Team.find(params[:team_id])
      render json: team.contracts.includes(:first_season, :last_season).map { |contract|
        {
          id: contract.id, player_name: contract.player.name,
          amount: contract.amount&.to_s("F"), active: contract.active, summer: contract.summer,
          franchise: contract.franchise, first_season: contract.first_season&.name,
          last_season: contract.last_season&.name
        }
      }.sort_by { |contract| [contract[:player_name].to_s, contract[:id]] }
    end

    def add_option
      option = Offseasons::Configure.add_option(
        offseason: @offseason, contract: Contract.find(params[:contract_id]), action_type: params[:action_type]
      )
      render json: option, status: :created
    end

    def remove_option
      @offseason.with_lock do
        unless @offseason.status == "draft"
          raise Offseasons::Configure::Error, "Options may only be configured before opening submissions"
        end

        @offseason.offseason_options.find(params[:option_id]).destroy!
      end
      head :no_content
    end

    def transition
      Offseasons::Configure.transition(offseason: @offseason, status: params[:status])
      render json: summary(@offseason)
    end

    private

    def require_admin!
      render json: { error: "Forbidden" }, status: :forbidden unless current_user_from_jwt&.is_admin?
    end

    def load_offseason
      @offseason = Offseason.find(params[:id])
    end

    def summary(offseason)
      offseason.as_json.merge(
        outgoing_season_name: offseason.outgoing_season.name,
        incoming_season_name: offseason.incoming_season.name,
        accepting_submissions: offseason.accepting_submissions?,
        submitted_team_count: offseason.offseason_submissions.where(status: "submitted").distinct.count(:team_id)
      )
    end

    def submission_json(submission)
      submission.as_json.merge(options: submission.offseason_actions.map(&:offseason_option))
    end
  end
end
