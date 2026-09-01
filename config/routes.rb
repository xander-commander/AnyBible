Rails.application.routes.draw do
  devise_for :users, controllers: { registrations: "users/registrations" }

  root "home#index"
  get "terms", to: "home#terms", as: :terms
  get "privacy", to: "home#privacy", as: :privacy
  get "explore", to: "bibles#explore", as: :explore_bibles
  get "library", to: "bibles#index", as: :library
  get "dashboard", to: redirect("/library"), as: :legacy_dashboard
  get "bibles", to: redirect("/library"), as: :legacy_bibles
  resources :requests, controller: "feedbacks", only: %i[index new create]

  namespace :admin do
    root "library_texts#index"
    resource :settings, only: %i[show update]
    resource :lulu, only: :show, controller: "lulu" do
      post :check
      post :demo
    end
    resources :requests, controller: "feedbacks", only: %i[index update destroy]
    resources :bible_versions, except: :index do
      post :bulk_upload, on: :member
      resources :library_texts, only: %i[new create]
    end
    resources :library_texts
  end

  resources :bibles, param: :slug, except: :index do
    member do
      post :fork
      get :read
    end
    resource :print_proof, only: :create, controller: "print_proofs" do
      get :cover_dimensions
      patch :approve
      post :quote
      post :checkout
    end
    resources :digital_purchases, only: :create
  end

  get "digital_purchases/:id/success", to: "digital_purchases#success", as: :success_digital_purchase

  post "stripe/webhook", to: "stripe_webhooks#create"

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
end
