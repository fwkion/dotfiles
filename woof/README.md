# woof.fwkion.com: Ollie's QR tag page

Anyone who scans Ollie's tag lands here. Every visit is recorded and pings our
phones on Telegram, and the visitor can report that they've found him by
pointing at a map or giving a what3words address. The page never shows his
name.

```
woof
├── web/              static site (S3). No build step, no runtime CDN.
│   ├── index.html    landing → "I've found this dog" form → thank-you
│   ├── app.js        visit recording, geolocation, maps, claim form
│   ├── fingerprint.js  device/browser/network fingerprint
│   ├── mode.js       tag visit or picture-only, decided before first paint
│   ├── config.js     local-dev config (Terraform deploys its own)
│   └── vendor/leaflet/ Leaflet 1.9.4 (BSD-2), map library
├── api/              one Lambda function (Node.js 22, zero dependencies)
│   ├── handler.mjs   routes
│   └── lib/          store (DynamoDB / local file), notify (Telegram),
│                     context (IP, headers, geo-IP), validate, w3w
├── infra/            Terraform: S3, CloudFront (+ 2 functions), Lambda,
│                     DynamoDB, SSM, ACM, Route 53 (optional)
├── dev/server.mjs    local server: web/ + /api → handler
└── test/             node:test suite
```

## Run it locally

```sh
npm test                      # API unit tests
npm run dev                   # http://localhost:8080
```

Locally, records go to `dev/data.json` and notifications print to the
terminal. To get real Telegram messages while testing, copy `.env.example`
to `.env` (gitignored) and fill in the bot token and chat id. Never put the
token in `web/` or `config.js`: anything there is public.

(Browsers only allow geolocation on `https://` or `localhost`. To try it
from a phone, use a tunnel such as `cloudflared tunnel --url http://localhost:8080`.)

## Only tag scans run the backend

The QR code points at **`HTTPS://WOOF.FWKION.COM/T/CJPRGKK7`**. It's all
caps on purpose: QR codes store uppercase letters and digits more compactly,
so the code is less dense and scans more reliably. The key (`tagKey` in
`web/config.js`) isn't secret, because it's printed on the tag. It keeps
crawlers, link previews and people typing the address from running
anything:

| Layer | What it does |
|---|---|
| Edge, site (`infra/cloudfront/site-rewrite.js`) | Serves `index.html` for `/T/<anything>`, so the tag URL works on a static S3 site. |
| Page (`mode.js`, `app.js`) | `mode.js` runs in `<head>` and reads the key from the path (case-insensitive) before anything is drawn. Without the right key the page is only the tag picture (`web/tag.jpg`) on white: nothing is collected, no API is called, no location prompt. With it, the app shows and every API call carries `?t=<key>`. |

The QR code in `web/tag.jpg` deliberately decodes to `HTTPS://GOOGLE.COM`,
a decoy, so the picture on the public page never gives the key away. Only
the physical tag carries the real `/T/<key>` code. Don't replace it with
the real artwork.
| Edge, API (`infra/cloudfront/api-gate.js`) | CloudFront Function on `/api/*` returns 404 unless it's a POST with the right `?t=`. API Gateway and Lambda never run, so a bot hammering the API costs only CloudFront Function invocations. |
| Lambda (`TAG_KEY`) | Returns 404 before touching DynamoDB or Telegram (backstop). |

Page assets use absolute paths (`/app.js`, …) because the page is served
from `/T/<key>`.

To change the key, update `tagKey`, `TAG_KEY` and the Terraform variable
together, and print a new QR code. Old tags then stop working.

Locally, open `http://localhost:8080/T/CJPRGKK7`.

## What gets captured

**Every visit** (`POST /api/visit`, sent automatically on page load):

| Source | Data |
|---|---|
| Server | IP address; ISP / ASN / city / approximate coordinates (CloudFront geo headers and/or an [ipwho.is](https://ipwho.is) lookup); User-Agent, Accept-Language, `Sec-CH-UA-*` client hints, referrer |
| Browser | UA + high-entropy client hints (exact Android model, OS version, browser version), languages, time zone, screen/viewport/pixel ratio, CPU cores, memory, touch points, GPU (WebGL unmasked renderer), canvas hash, battery level/charging, connection type/speed/RTT, camera/mic counts, geolocation permission state, `?query` params from the QR URL |
| WebRTC | Public IP(s) seen via STUN. These can differ from the HTTP IP (VPN, IPv6, mobile carrier NAT) |
| Correlation | Persistent visitor id + visit counter (localStorage), and a fingerprint hash that survives clearing storage |

**Precise location** (`POST /api/visit/{id}/location`): the page asks for
the browser's location as soon as it opens. If the visitor allows it, the first
GPS/Wi-Fi fix is sent, plus up to two more if accuracy improves a lot. Each
fix arrives on Telegram as a native map pin.

**Found claim** (`POST /api/found`): where they are now (GPS button,
tap-the-map, or what3words), where they found him ("same place" by default),
plus phone, name and message. You get an alert message and map pins.

### Limits worth knowing
- **Wi-Fi details (SSID, router MAC, nearby networks) can't be read from a
  web page.** No browser exposes them. The closest you'll get is the public
  IP + ISP (home broadband vs mobile network, and the area) and the connection
  type. When the visitor allows location, the browser's own location is
  already Wi-Fi-assisted, which is why indoor fixes are often ±10–30 m.
- Precise location always needs the visitor to tap "Allow". Everything else
  is captured silently.
- iOS Safari exposes much less than Android Chrome (no client hints, no
  battery or connection info, and a generic GPU name).
- what3words → coordinates conversion only happens if `W3W_API_KEY` is set.
  Without it you still get a tappable `what3words.com/…` link, which opens the
  exact square.

### Privacy
The footer tells visitors what is recorded and why. This is the honest thing
to do, and under UK/EU GDPR it is effectively required for collecting
IP/fingerprint/location data. Keep it, and consider a DynamoDB TTL (for
example 1 year) so old visits expire.

## Telegram setup (5 minutes)

1. In Telegram, message **@BotFather** → `/newbot` → copy the token.
2. Create a group with both of you in it and add the bot.
3. Send any message in the group, then open
   `https://api.telegram.org/bot<TOKEN>/getUpdates` and copy `chat.id`
   (a negative number such as `-1001234567890`).
4. Put the chat id in `infra/terraform.tfvars` (`telegram_chat_ids`; several
   can be comma-separated) and the token in SSM after the first deploy (see
   below). For local dev, both go in `.env`.

Turn on notifications for that group, and maybe a custom sound, so a found
alert is hard to miss.

## Deploy to AWS (Terraform)

```
                 HTTPS://WOOF.FWKION.COM/T/<key>
                               │
                     CloudFront (ACM cert, HTTP/3)
          ┌────────────────────┴────────────────────┐
   /* site-rewrite fn                        /api/* api-gate fn
   (/T/<key> → index.html)          (404 unless POST with ?t=<key>)
          │ OAC                                     │ OAC (SigV4)
   S3 bucket (private)                 Lambda Function URL (AWS_IAM)
                                                    │
                                  DynamoDB · SSM (bot token) · Telegram
```

Everything is in `infra/`. The tag key is set once, as the `tag_key`
variable, and Terraform passes it to the page's `config.js`, the edge gate
and the Lambda. The Lambda's URL accepts only requests signed by this
CloudFront distribution, so nobody can call it directly and skip the gate.

### What you need

- Terraform ≥ 1.6 and the AWS CLI, logged in to your account
  (`aws sts get-caller-identity` works).
- Region: `eu-west-2` (London) by default. CloudFront and its certificate
  are global; the certificate is created in `us-east-1` as CloudFront requires.

### First deploy

```sh
cd infra
cp terraform.tfvars.example terraform.tfvars   # set telegram_chat_ids
terraform init
```

**If `fwkion.com` is a Route 53 hosted zone**, set `route53_zone_id` in
`terraform.tfvars`, then:

```sh
terraform apply
```

**If DNS is elsewhere (e.g. GoDaddy)**, do it in two steps, because the
certificate must be validated before CloudFront can use it:

```sh
terraform apply -target=aws_acm_certificate.site
terraform output dns_records_to_add    # add the "certificate validation" CNAME
terraform apply                         # waits until the certificate is issued
terraform output dns_records_to_add    # add the "site" CNAME: woof → dxxxx.cloudfront.net
```

Then store the Telegram token. It goes straight into SSM Parameter Store,
never into Terraform state or this repo:

```sh
eval "$(terraform output -raw set_telegram_token_command)"
```

Scan the tag (or open `terraform output -raw tag_url` on your phone). You
should get a Telegram message within a few seconds. If not, check the
Lambda logs: `aws logs tail $(terraform output -raw lambda_log_group) --follow`.

### Later deploys

`terraform apply` re-uploads changed site files, redeploys the Lambda when
`api/` changes and clears CloudFront's cache (set `invalidate_on_deploy =
false` if you don't have the AWS CLI locally).

### Notes

- **Cost** at dog-tag volumes is pennies: CloudFront Functions about
  $0.10/million, Lambda and DynamoDB on demand, S3 storage of about 1 MB.
  The fixed costs are the SSM parameter (free, standard tier) and Route 53
  ($0.50/month per hosted zone, if used).
- **Abuse guard**: untagged traffic stops at the edge. The key is readable
  on the tag, so if someone scripts against it, set
  `lambda_reserved_concurrency` (for example 5). New AWS accounts with a
  total concurrency limit of 10 can't reserve any; ask AWS for the normal
  limit first.
- **Records** are kept indefinitely, with point-in-time recovery, and the
  table has deletion protection on. Browse them in the DynamoDB console
  (table `woof-events`).
- **The browser hashes each API request body** (`x-amz-content-sha256`),
  because AWS requires that for POSTs to a Lambda URL behind CloudFront
  origin access control.
- **Tests**: `cd infra && terraform test` checks the plan against a mocked
  AWS (no account needed).

**QR code**: encode `HTTPS://WOOF.FWKION.COM/T/CJPRGKK7` exactly, in
uppercase (see "Only tag scans run the backend" above).
Use high error correction (level H), because tags get scratched.
