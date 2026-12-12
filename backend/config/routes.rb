Rails.application.routes.draw do
  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # All JSON endpoints for the frontend live under /api.
  namespace :api do
    get "health", to: "health#show"

    # Account
    resource :registration, only: :create                     # POST   /api/registration
    resource :session, only: %i[show create destroy]          # GET/POST/DELETE /api/session
    resource :email_verification, only: :create do            # POST   /api/email_verification
      post :resend                                             # POST   /api/email_verification/resend
    end
    resource :password_reset, only: %i[create update]         # POST/PATCH /api/password_reset
    resource :profile, only: %i[show update]                  # GET/PATCH  /api/profile
    resource :password, only: :update                         # PATCH  /api/password
    resource :email_change_confirmation, only: :create        # POST   /api/email_change_confirmation (link from the new address)
    get "avatars/:public_id", to: "avatars#show", as: :avatar # GET    /api/avatars/:public_id (profile image, public)

    # Public programs: search and detail (published only, no login required)
    resources :programs, only: %i[index show] do                         # /api/programs
      get :recommended, on: :collection                                  # /api/programs/recommended (home)
      resources :reviews, only: :index, controller: "program_reviews"    # /api/programs/:program_id/reviews (shown reviews only)
    end

    # 販売者ページ（公開。URL は users.public_id）
    resources :sellers, only: :show, param: :public_id do                # /api/sellers/:public_id
      get :reviews, on: :member                                          # /api/sellers/:public_id/reviews
    end

    # Admin (operator) APIs. Every action requires an operator login (Api::Admin::BaseController).
    namespace :admin do
      resource :session, only: %i[show create destroy]                 # /api/admin/session
      resource :dashboard, only: :show                                 # /api/admin/dashboard
      resources :users, only: %i[index show] do                        # /api/admin/users
        get :export, on: :collection                                   # /api/admin/users/export (CSV, 4-1)
        resource :suspension, only: %i[create destroy]                 # /api/admin/users/:user_id/suspension
        resource :withdrawal, only: :create                            # /api/admin/users/:user_id/withdrawal (退会処理, W10)
      end
      resources :inquiries, only: %i[index show update] do             # /api/admin/inquiries
        get :export, on: :collection                                   # /api/admin/inquiries/export (CSV)
        resources :replies, only: :create, controller: "inquiry_replies"   # /api/admin/inquiries/:inquiry_id/replies
        resources :notes, only: :create, controller: "inquiry_notes"       # /api/admin/inquiries/:inquiry_id/notes
      end
      resources :operators, only: :index                               # /api/admin/operators (inquiry assignee choices)
      # 運営者・権限の管理 (A1-A7): operator_management_access only. No destroy (operators are never deleted).
      resources :admin_users, only: %i[index show create update] do    # /api/admin/admin_users
        member do
          post :resend_invitation                                      # /api/admin/admin_users/:id/resend_invitation
          post :send_password_reset                                    # /api/admin/admin_users/:id/send_password_reset
          post :disable                                                # /api/admin/admin_users/:id/disable
          post :enable                                                 # /api/admin/admin_users/:id/enable
        end
      end
      # Password setting from the invitation link (no login). The token goes in the body.
      resource :password_setup, only: :create do                       # POST /api/admin/password_setup
        post :verify                                                   # POST /api/admin/password_setup/verify
      end
      # Password reset from the link an operator manager sent (no login). The token goes in the body.
      resource :password_reset, only: :create do                       # POST /api/admin/password_reset
        post :verify                                                   # POST /api/admin/password_reset/verify
      end
      resource :password, only: :update                                # PATCH /api/admin/password (own password)
      # 運営操作履歴 (A3): read only — no update / destroy routes
      resources :audit_logs, only: %i[index show]                      # /api/admin/audit_logs
      # Reports (通報管理): list / detail / status change. Sanctions are done on the review / product / user screens.
      resources :reports, only: %i[index show update] do               # /api/admin/reports
        get :export, on: :collection                                   # /api/admin/reports/export (CSV)
      end
      # Reviews: list / detail and removal only (no hide / re-show / restore — decided)
      resources :reviews, only: %i[index show] do                      # /api/admin/reviews
        get :export, on: :collection                                   # /api/admin/reviews/export (CSV)
        resource :removal, only: :create, controller: "review_removals"  # /api/admin/reviews/:review_id/removal
      end
      # Product management (商品管理): list / detail, and operator suspension (POST) / release (DELETE)
      resources :programs, only: %i[index show] do                     # /api/admin/programs
        get :export, on: :collection                                   # /api/admin/programs/export (CSV)
        resource :suspension, only: %i[create destroy], controller: "program_suspensions"  # /api/admin/programs/:program_id/suspension
      end
      # Purchases / sales (demo orders). Read only: no update / destroy routes on purpose.
      resources :orders, only: %i[index show] do                       # /api/admin/orders
        get :export, on: :collection                                   # /api/admin/orders/export (CSV)
      end
      # 決済・売上・支払い (demo): orders with fee / seller share / payment state, and weekly payments (POST = record as paid)
      resources :sales, only: :index do                                # /api/admin/sales
        get :export, on: :collection                                   # /api/admin/sales/export (CSV)
      end
      resources :payouts, only: %i[index create]                       # /api/admin/payouts
      # Refund requests (demo: state only, no refund API). View / decision permissions are separate.
      resources :refund_requests, only: %i[index show create] do       # /api/admin/refund_requests (create = 72h exception)
        get :export, on: :collection                                   # /api/admin/refund_requests/export (CSV)
        resource :decision, only: :create, controller: "refund_decisions"  # /api/admin/refund_requests/:refund_request_id/decision
      end
      resources :news, only: %i[index show create update] do           # /api/admin/news
        resource :publication, only: %i[create destroy], controller: "news_publications"  # /api/admin/news/:news_id/publication
      end
      # お知らせ配信 (N5-N7): every enabled operator. Draft → publish; editable after publishing. No delete / unpublish.
      resources :announcements, only: %i[index show create update] do  # /api/admin/announcements
        resource :publication, only: %i[create destroy], controller: "announcement_publications"  # /api/admin/announcements/:announcement_id/publication (DELETE = retract)
      end
    end

    # Contact form without login (e.g. for suspended users). Same response whether or not an account exists.
    resource :contact, only: :create                                   # POST /api/contact

    # Public news (published only, no login required)
    resources :news, only: %i[index show]                              # /api/news

    # The logged-in user's own data
    namespace :my do
      resources :programs, only: %i[index show create update destroy] do # /api/my/programs
        # Sale operations: GET (conditions) / POST (start) + suspend / resume / return_to_draft
        resource :sale, only: %i[show create], controller: "program_sales" do  # /api/my/programs/:program_id/sale
          post :suspend
          post :resume
          post :return_to_draft
        end
      end
      # Reports (通報): create and the reporter's own list (status only)
      resources :reports, only: %i[index create]                        # /api/my/reports
      # 本人確認（デモ）: development / test only (404 elsewhere)
      resource :identity_verification_demo, only: %i[create destroy]    # /api/my/identity_verification_demo
      resources :favorites, only: %i[index create destroy], param: :program_id  # /api/my/favorites
      resources :inquiries, only: %i[index show create] do               # /api/my/inquiries
        resources :messages, only: :create, controller: "inquiry_messages"   # /api/my/inquiries/:inquiry_id/messages
      end
      # Training logs (トレーニングメモ). Own records only.
      resources :training_programs, only: :index                        # /api/my/training_programs
      resources :training_logs, only: %i[index show create update destroy] do  # /api/my/training_logs
        get :export, on: :collection                                     # /api/my/training_logs/export (CSV, W1)
      end
      resource :email_change, only: :create                             # POST /api/my/email_change (段階1 1-1)
      resource :avatar, only: %i[create destroy]                        # POST/DELETE /api/my/avatar (段階1 1-2)
      # 通知 (N1-N9): own notifications mixed with announcements
      resources :notifications, only: %i[index destroy] do              # /api/my/notifications
        get :unread_count, on: :collection                               # /api/my/notifications/unread_count
        post :read_all, on: :collection                                  # /api/my/notifications/read_all
        post :read, on: :member                                          # /api/my/notifications/:id/read
      end
      resources :announcements, only: %i[show destroy] do               # /api/my/announcements/:id (published only)
        post :read, on: :member                                          # /api/my/announcements/:id/read
      end
      # 退会（本人）: GET = whether it can be done and what happens / POST = withdraw (password required)
      resource :withdrawal, only: %i[show create]                       # /api/my/withdrawal
      # Demo order created when the checkout DEMO completes (development / test only; 404 elsewhere)
      resources :demo_orders, only: :create                             # POST /api/my/demo_orders
      # Demo purchases (purchase history / purchased-program view) and refund requests (demo: state only)
      resources :purchases, only: %i[index show] do                     # /api/my/purchases
        resource :refund_request, only: :create, controller: "purchase_refund_requests"  # /api/my/purchases/:purchase_id/refund_request
        resource :review, only: %i[show create update destroy], controller: "purchase_reviews"  # /api/my/purchases/:purchase_id/review
      end
      # 売上（販売者・デモ）: own sales only
      resource :sales, only: :show, controller: "sales" do               # /api/my/sales
        get :orders                                                      # /api/my/sales/orders
      end
      resources :sales_refund_requests, only: %i[index show] do         # /api/my/sales_refund_requests (seller side)
        post :respond, on: :member                                       # /api/my/sales_refund_requests/:id/respond
      end
    end
  end
end
