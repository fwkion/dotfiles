// CloudFront Function (runtime cloudfront-js-2.0), viewer-request event on
// the /api/* cache behaviour.
//
// Rejects every API request that doesn't carry the tag key (?t=<key>, which
// app.js copies from the page URL HTTPS://WOOF.FWKION.COM/T/<key>) or isn't a
// POST, at the edge. Rejected requests never reach API
// Gateway or Lambda, so bots and scanners cost nothing but a CloudFront
// Function invocation (~$0.10 per million).
//
// Rendered by Terraform: templatefile("infra/cloudfront/api-gate.js",
// { tag_key = var.tag_key }). The key is not secret (it's printed on the tag).

var TAG_KEY = '${tag_key}';

function handler(event) {
  var request = event.request;
  var t = request.querystring.t;
  if (request.method !== 'POST' || !t || t.value !== TAG_KEY) {
    return {
      statusCode: 404,
      statusDescription: 'Not Found',
      headers: { 'cache-control': { value: 'no-store' } },
    };
  }
  return request;
}
