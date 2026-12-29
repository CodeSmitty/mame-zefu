class MealsController < ApplicationController
  before_action :require_login
  before_action :set_meal, only: %i[edit update destroy]

  def index
    @week_start = begin
      Date.parse(params[:date].to_s).beginning_of_week
    rescue Date::Error
      Time.zone.today.beginning_of_week
    end
    @meals = policy_scope(Meal)
             .where(date: @week_start..@week_start.end_of_week).includes(meal_dishes: :recipe)
             .sorted
  end

  def new
    @meal = current_user.meals.new(date: params[:date].presence || Time.zone.today)
    @meal.meal_dishes.build
    authorize @meal
  end

  def edit
    @meal.meal_dishes.build if @meal.meal_dishes.empty?
  end

  def create
    @meal = current_user.meals.new(meal_params)
    authorize @meal

    if @meal.save
      redirect_to meals_path(date: @meal.date), notice: 'Meal was successfully created.'
    else
      @meal.meal_dishes.build if @meal.meal_dishes.empty?
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @meal.update(meal_params)
      redirect_to meals_path(date: @meal.date), notice: 'Meal was successfully updated.'
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @meal.destroy
    redirect_to meals_path(date: @meal.date), notice: 'Meal was successfully removed.'
  end

  def move
    @meal = authorize policy_scope(Meal).find(params.expect(:id)), :update?
    week = move_week
    offset = move_offset
    moved = @meal.with_lock { @meal.update(date: @meal.date + offset.days) }
    moved ? render_move_success(week) : render_move_failure(week)
  end

  private

  def move_offset
    { 'previous' => -1, 'next' => 1 }.fetch(params.expect(:direction)) do
      raise ActionController::BadRequest, 'Invalid direction'
    end
  end

  def render_move_success(week)
    respond_to do |format|
      format.html { redirect_to meals_path(date: week), status: :see_other }
      format.turbo_stream do
        meals = policy_scope(Meal).where(date: week..week.end_of_week).includes(meal_dishes: :recipe).sorted
        render turbo_stream: [
          turbo_stream.replace('meal-plan-days', partial: 'meals/days', locals: { week_start: week, meals: }),
          turbo_stream.update('flash', '')
        ]
      end
    end
  end

  def render_move_failure(week)
    message = "Could not move meal: #{@meal.errors.full_messages.to_sentence}"
    respond_to do |format|
      format.html { redirect_to meals_path(date: week), status: :see_other, alert: message }
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(
          helpers.dom_id(@meal), partial: 'meals/meal',
                                 locals: { meal: @meal.reload, week_start: week, move_error: message }
        ), status: :unprocessable_content
      end
    end
  end

  def move_week
    week = params.expect(:week)
    raise ActionController::BadRequest, 'Invalid week' unless week.is_a?(String)

    Date.iso8601(week).beginning_of_week
  rescue Date::Error
    raise ActionController::BadRequest, 'Invalid week'
  end

  def set_meal
    @meal = authorize policy_scope(Meal).find(params.expect(:id))
  end

  def meal_params
    attributes = params.require(:meal).permit(:name, :meal_type, :date, # rubocop:disable Rails/StrongParametersExpect
                                              meal_dishes_attributes: %i[id selection position _destroy])
    dishes = attributes[:meal_dishes_attributes]
    if dishes.is_a?(ActionController::Parameters)
      dishes = dishes.key?(:id) ? [dishes] : dishes.values
    end
    Array(dishes).each do |dish|
      dish[:_destroy] = '1' if dish[:id].present? && dish.key?(:selection) && dish[:selection].blank?
    end
    attributes
  end
end
