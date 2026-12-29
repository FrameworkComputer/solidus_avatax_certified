# solidus_avatax_certified

[![Test](https://github.com/FrameworkComputer/solidus_avatax_certified/actions/workflows/test.yml/badge.svg)](https://github.com/FrameworkComputer/solidus_avatax_certified/actions/workflows/test.yml)

A [Solidus](https://solidus.io) extension that connects your store to
[Avalara AvaTax](https://developer.avalara.com/avatax/). It:

- calculates sales tax on line items and shipments from the payment step of checkout onwards
- sends AvaTax an invoice when a payment completes and a return invoice when you refund it
- voids the AvaTax transaction when an order without refunds is canceled, or when its last completed
  payment is voided. When AvaTax can't be reached, voiding raises `SolidusAvataxCertified::RequestError`
  even if `raise_exceptions` is `false`, so the order isn't canceled
- validates shipping addresses, by default in the United States and Canada

This is Framework's fork of
[boomerdigital/solidus_avatax_certified](https://github.com/boomerdigital/solidus_avatax_certified).
[CHANGELOG.md](CHANGELOG.md) lists what differs between versions.

## Requirements

- Ruby 4.0 or later
- Solidus 4.8 or later, below 5.0, including `solidus_backend`
- An AvaTax account: company code, account number and license key

CI runs the specs on Rails 8.1 with SQLite, against Solidus 4.8 and Solidus `main`.

## Installation

### 1. Install the gem

Add the gem to your `Gemfile`. RubyGems has no version after 3.0.0, so install it from GitHub. The
versions after 3.1.0 have no tags, so pin a commit with `ref:` if you don't want to follow `main`.

```ruby
gem 'solidus_avatax_certified', github: 'FrameworkComputer/solidus_avatax_certified'
```

Then run the installer, which adds the JavaScript, copies the migrations and offers to run them:

```console
$ bundle install
$ bin/rails generate solidus_avatax_certified:install
```

Pass `--auto-run-migrations` to run the migrations without the prompt.

If your app has no `vendor/assets/javascripts/spree/frontend/all.js`, for example because it doesn't
use `solidus_frontend`, the installer skips the storefront JavaScript and continues.

The installer also adds a line to your `db/seeds.rb`, so `bin/rails db:seed` creates the entity use
codes. It changes no tax categories.

### 2. Configure the gem

Set your credentials in the environment:

| Variable              | Value                                                                                   |
| --------------------- | --------------------------------------------------------------------------------------- |
| `AVATAX_COMPANY_CODE` | Your AvaTax company code                                                                |
| `AVATAX_ACCOUNT`      | Your AvaTax account number                                                              |
| `AVATAX_LICENSE_KEY`  | Your AvaTax license key                                                                 |
| `AVATAX_ENVIRONMENT`  | `production` or `sandbox`. Defaults to `production` in Rails production, else `sandbox` |

Change any other option in an initializer. The `to_prepare` block is required, because
`Spree::Avatax::Config` doesn't exist yet when Rails loads the initializer:

```ruby
# config/initializers/avatax.rb
Rails.application.config.to_prepare do
  Spree::Avatax::Config.configure do |config|
    config.refuse_checkout_address_validation_error = true
    config.origin = {
      line1: '915 S Jackson St',
      line2: '',
      city: 'Montgomery',
      region: 'AL',
      postalCode: '36104',
      country: 'US'
    }.to_json
  end
end
```

The options are:

| Option                                     | Default                          | What it does                                                                            |
| ------------------------------------------ | -------------------------------- | --------------------------------------------------------------------------------------- |
| `company_code`, `account`, `license_key`   | The environment variables above  | AvaTax credentials                                                                      |
| `environment`                              | `AVATAX_ENVIRONMENT`, see above  | `production` calls the live AvaTax API. Any other value calls the sandbox               |
| `origin`                                   | `'{}'`                           | Your business address, sent as the point of order acceptance. A JSON string, not a hash |
| `tax_calculation`                          | `true`                           | Calculates tax with AvaTax. `false` also stops sending invoices, returns and voids      |
| `document_commit`                          | `true`                           | Commits invoices and returns to AvaTax. With `false`, tax is still calculated           |
| `address_validation`                       | `true`                           | Validates the shipping address when an order moves to the delivery step                 |
| `address_validation_enabled_countries`     | `['United States', 'Canada']`    | Names of the `Spree::Country` records whose addresses are validated                     |
| `refuse_checkout_address_validation_error` | `false`                          | Stops checkout when the shipping address fails validation                               |
| `customer_can_validate`                    | `false`                          | Shows a _Validate Ship Address_ button at checkout. Needs `solidus_frontend`            |
| `raise_exceptions`                         | `false`                          | Raises `SolidusAvataxCertified::RequestError` on AvaTax and connection errors, and logs |
| `log`                                      | `true`                           | Logs requests and responses to `log/avatax.log`, rotated weekly                         |
| `log_to_stdout`                            | `false`                          | Logs to standard output instead of the file                                             |
| `logger`                                   | `nil`                            | A logger to use instead of `log/avatax.log`                                             |
| `connection_options`                       | `{ request: { timeout: 1200 } }` | Connection options for the AvaTax client. The timeout is in seconds                     |

AvaTax gets the ship-from address from your stock locations, so give every stock location a full
address. Every line also carries `origin` as the point of order acceptance, which can change the tax
in some US states. Leave `origin` empty to send nothing.

To check the credentials, open **Settings > Taxes > Avalara Settings** in the Solidus admin and
click **Test Connection**. That page shows the configuration, with the license key masked, but can't
change it.

### 3. Seed the database

> [!WARNING]
> `load_seeds` replaces the tax category of every product and shipping method. On a store that
> already has tax categories, load only the entity use codes and set up the rest by hand, as
> described in step 4.

Load the Solidus seeds first with `bin/rails db:seed`. The task needs their _North America_ zone and
their _Alabama_ state. Then run:

```console
$ bin/rails solidus_avatax_certified:load_seeds
```

The task:

- creates the 16 entity use codes given to us by Avalara
- destroys the _Default_ tax category and the _North America_ tax rate
- creates the _Clothing_ (`P0000000`) and _Shipping_ (`FR000000`) tax categories, each with a tax rate
- assigns _Clothing_ to all products and _Shipping_ to all shipping methods
- gives the stock location named `default` a sample address in Montgomery, Alabama, if it has no
  street or zip code. Replace it with your own

To load only the entity use codes:

```console
$ bin/rails solidus_avatax_certified:load_use_codes
```

### 4. Adjust your tax categories

AvaTax has a list of [tax codes](https://taxcode.avatax.avalara.com/). Create a tax category for each
tax code your store uses:

1. Create a tax category with the tax code.
2. Create a tax rate for it, with a rate of 0.0, the _Avalara Transaction Calculator_ and the zone
   you collect tax in. Addresses outside the zone aren't taxed.
3. Assign products or shipping methods to the tax category.

## Usage

Once a product's tax category has an _Avalara Transaction Calculator_ rate, the extension calculates
its tax at checkout with no further setup.

If AvaTax returns an error or can't be reached, the order keeps the tax it already had. The extension
asks again after a minute, or as soon as the order changes.

### Tax-exempt and business customers

Open a user in the Solidus admin and select **Avalara Information** to set their entity use code,
exemption number or VAT identification number. The extension sends them to AvaTax with every order
the user places.

### Refunds with several reimbursement types

One reimbursement can pay back some items to the card and others as store credit. The extension sends
AvaTax a return invoice for the card refund and none for the store credit. Solidus doesn't record
which items a refund covers, so the extension spreads the card refund over all the items of the
reimbursement. When the items have different tax codes, the returned tax can be wrong. To avoid this,
create a separate customer return for the items of each type, so each type gets its own reimbursement.

## Development

`bin/ci` runs RuboCop, erb_lint, Brakeman and bundler-audit, then the specs against a freshly
generated test app. GitHub Actions runs the same steps on every pull request.

```console
$ bundle install
$ bin/ci            # everything
$ bin/ci --checks   # static checks only
$ bundle exec rake  # specs only
```

To test against other versions, set `SOLIDUS_BRANCH`, `RAILS_VERSION` or `DB` (`postgresql` or
`mysql`, SQLite by default) before `bundle install`:

```console
$ SOLIDUS_BRANCH=v4.8 RAILS_VERSION=8.1 bundle install
```

The specs replay recorded AvaTax responses and never reach the network. To record new ones, set
`AVATAX_ACCOUNT`, `AVATAX_LICENSE_KEY` and `AVATAX_COMPANY_CODE` to sandbox credentials.

Report security issues as described in [SECURITY.md](SECURITY.md).

## License

Copyright (c) 2016-∞ Boomer Digital LLC, released under the [New BSD License](LICENSE).
