// CloudFront Function (runtime cloudfront-js-2.0), viewer-request event on
// the default (S3) cache behaviour.
//
// The QR code points at HTTPS://WOOF.FWKION.COM/T/<key>. There is no such
// object in S3, so serve index.html for any /T/<something> path. The browser
// keeps the /T/<key> URL and app.js reads the key from it; a wrong key still
// gets the page, just with nothing recorded (see web/app.js).
//
// No key here, so no templating needed: use it as-is in Terraform.

function handler(event) {
  var request = event.request;
  if (/^\/t\/[^\/]+\/?$/i.test(request.uri)) {
    request.uri = '/index.html';
  }
  return request;
}
