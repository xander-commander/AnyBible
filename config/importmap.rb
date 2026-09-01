# Pin npm packages by running ./bin/importmap

pin "application"
pin "print_pdf_builder", to: "print_pdf_builder.js"
pin "print_cover_builder", to: "print_cover_builder.js"
pin "us_trade_print_template", to: "us_trade_print_template.js"
pin "pdf-lib", to: "vendor/pdf-lib.esm.min.js"
pin "@pdf-lib/fontkit", to: "vendor/fontkit.es.js"
pin "pako", to: "vendor/pako.esm.js"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"
