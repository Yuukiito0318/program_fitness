# JSON shapes for public (published) programs, used by search, public detail, and favorites.
#
# Before purchase, the detailed workout (sets/reps/weight of each exercise) is NOT included:
# only counts. Whether the pre-purchase page may show the full workout is not decided in the spec.
module PublicProgramJson
  private
    # review_summary: only where star averages are shown (the recommended programs).
    def public_program_card_json(program, favorited:, review_summary: nil)
      days = program.days
      {
        id: program.id,
        title: program.title,
        genre: program.genre,
        genre_label: program.genre_label,
        category: program.category,
        duration_value: program.duration_value,
        duration_unit: program.duration_unit,
        split_method: program.split_method,
        price: program.price,
        days_count: days.size,
        exercises_count: days.sum { |d| d.exercises.size },
        published_at: program.published_at&.iso8601,
        creator: creator_json(program.user),
        favorited: favorited,
        **(review_summary ? { review_summary: review_summary } : {})
      }
    end

    def public_program_detail_json(program, favorited:)
      public_program_card_json(program, favorited: favorited).merge(
        description: program.description,
        target_audience: program.target_audience,
        equipment: program.equipment,
        # D7: the notice for diet / health programs (nil for 筋トレ)
        wellness_notice: program.wellness? ? Program::WELLNESS_NOTICE : nil,
        purchase_requirements_label: Program.purchase_requirements_label(program.genre),
        # Public seller info (spec: 販売者情報). No email, birth date, or age.
        # public_id: the seller page (/sellers/:public_id), nil when that page is not shown.
        creator: creator_json(program.user, with_bio: true).merge(public_id: program.user.seller_page_id)
      )
    end

    # A withdrawn seller is shown as "退会したユーザー" with no profile (W5). Normally their programs are not public
    # anyway (W4 suspends the programs on sale), but nothing about the person is returned even if one is.
    def creator_json(user, with_bio: false)
      if user.withdrawn?
        json = { nickname: User::WITHDRAWN_DISPLAY_NAME, training_years: nil, withdrawn: true }
        json[:bio] = nil if with_bio
        return json
      end

      json = { nickname: user.nickname, training_years: user.training_years, withdrawn: false, avatar_url: user.avatar_path }
      json[:bio] = user.bio if with_bio
      json
    end

    # program ids (among the given ones) that the logged-in user has favorited
    def favorited_program_ids(program_ids)
      return Set.new unless current_user

      current_user.favorites.where(program_id: program_ids).pluck(:program_id).to_set
    end
end
