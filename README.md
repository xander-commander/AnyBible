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

## Spam protection

Account creation can be protected by Cloudflare Turnstile from Admin → Settings. The database setting defaults to off. Development and test use Cloudflare's official test keys. When verification is enabled, production must provide both environment variables; signup fails closed when either is missing:

```sh
TURNSTILE_SITE_KEY=your-public-site-key
TURNSTILE_SECRET_KEY=your-server-side-secret-key
```

Create a managed Turnstile widget for the production AnyBible hostname. Never expose `TURNSTILE_SECRET_KEY` in browser code or commit it to the repository.

## Lulu Print API

The admin Lulu console defaults to Lulu's sandbox and cannot create its demo job in production mode. Create a separate account at `developers.sandbox.lulu.com`, then provide its credentials:

```sh
LULU_ENVIRONMENT=sandbox
LULU_CLIENT_KEY=your-sandbox-client-key
LULU_CLIENT_SECRET=your-sandbox-client-secret
```

Open `/admin/lulu` to test OAuth authentication and optionally create a harmless sandbox print job using Lulu's published sample files. Do not change `LULU_ENVIRONMENT` to `production` until the real-order flow has print-ready interior and cover files plus an explicit purchase confirmation.

## Stripe test checkout

Customer print checkout uses Stripe-hosted Checkout. Keep both Stripe and Lulu in test/sandbox mode while exercising the complete flow. Add these values directly to the deployment environment; never commit them:

```sh
STRIPE_SECRET_KEY=sk_test_...
STRIPE_WEBHOOK_SECRET=whsec_...
PRINT_MARKUP_PERCENT=250
APP_HOST=https://anybible.onrender.com
```

Create a Stripe webhook endpoint for `https://anybible.onrender.com/stripe/webhook` and subscribe it to `checkout.session.completed`. The default markup is 250% when `PRINT_MARKUP_PERCENT` is absent, making the custom Bible price 3.5 times Lulu's print-production line item. Lulu's remaining quoted shipping, fulfillment, taxes, and fees are added afterward without the product markup. AnyBible calculates the complete retail price on the server and sends only that saved amount to Stripe.

Stripe Tax is enabled for Checkout with Stripe's specific Bible product tax code (`txcd_35010410`). AnyBible creates the Checkout customer from the validated contiguous-US delivery address so tax uses the same destination as the Lulu quote. Configure AnyBible's head-office address and applicable test or live tax registrations under Stripe Dashboard → Tax before checkout; the webhook records both Stripe's calculated tax and the final charged total.

## Verification

```sh
bin/rails test
bin/rubocop --cache-root tmp/rubocop-cache
bundle exec brakeman -q
SECRET_KEY_BASE_DUMMY=1 RAILS_ENV=production bin/rails assets:precompile
```
