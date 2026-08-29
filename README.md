# AnyBible

AnyBible is a Rails application for assembling custom Bible editions. Readers can choose and order books, mix translations, publish a share link, fork another reader's edition, and export the result.

## What is implemented

- Devise signup, login, password reset, and private user libraries
- Bible drafts with public/private visibility and stable share URLs
- A drag-and-drop composer for PDF sources, book titles, versions, and EPUB text
- In-browser PDF merging using the vendored `pdf-lib` engine
- Dependency-free EPUB 3 generation from formatted book text
- Public discovery, visible fork lineage, and independent source-file copies on fork
- Responsive landing, account, library, composer, and reading experiences

PDF and EPUB assembly happens in the reader's browser. Uploaded PDF sources remain available to the edition owner and readers of public editions; no third-party conversion service is used.

## Local setup

Requirements: Ruby 4, PostgreSQL, and the dependencies in `Gemfile.lock`.

```sh
bin/setup
bin/dev
```

Open `http://127.0.0.1:3000`.

## Verification

```sh
bin/rails test
bin/rubocop --cache-root tmp/rubocop-cache
bundle exec brakeman -q
SECRET_KEY_BASE_DUMMY=1 RAILS_ENV=production bin/rails assets:precompile
```
