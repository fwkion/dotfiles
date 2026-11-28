# ---------------------------------------------------------------------------
# Upload web/ to the bucket. config.js is rendered from the Terraform
# variables instead (web/config.js is the local-dev copy), so the tag key
# has one source of truth: var.tag_key.

locals {
  web_dir    = "${path.module}/../web"
  site_files = setsubtract(fileset(local.web_dir, "**"), ["config.js"])

  content_types = {
    html = "text/html; charset=utf-8"
    js   = "text/javascript; charset=utf-8"
    css  = "text/css; charset=utf-8"
    json = "application/json"
    png  = "image/png"
    jpg  = "image/jpeg"
    jpeg = "image/jpeg"
    webp = "image/webp"
    svg  = "image/svg+xml"
    ico  = "image/x-icon"
    txt  = "text/plain; charset=utf-8"
  }

  # The page and the files that decide what it does must never be stale.
  no_cache = toset(["index.html", "mode.js", "config.js"])

  config_js = templatefile("${path.module}/templates/config.js.tftpl", {
    tag_key     = var.tag_key
    owner_phone = var.owner_phone
  })
}

resource "aws_s3_object" "site" {
  for_each = local.site_files

  bucket        = aws_s3_bucket.site.id
  key           = each.value
  source        = "${local.web_dir}/${each.value}"
  source_hash   = filemd5("${local.web_dir}/${each.value}")
  content_type  = lookup(local.content_types, lower(try(regex("\\.([^.]+)$", each.value)[0], "")), "application/octet-stream")
  cache_control = contains(local.no_cache, each.value) ? "no-cache" : "public, max-age=3600"
}

resource "aws_s3_object" "config" {
  bucket        = aws_s3_bucket.site.id
  key           = "config.js"
  content       = local.config_js
  content_type  = local.content_types.js
  cache_control = "no-cache"
}

# Clear CloudFront's cache whenever any uploaded file changes.
resource "terraform_data" "invalidate" {
  count = var.invalidate_on_deploy ? 1 : 0

  triggers_replace = sha256(join(",", concat(
    [for k in sort(keys(aws_s3_object.site)) : aws_s3_object.site[k].source_hash],
    [md5(local.config_js)],
  )))

  provisioner "local-exec" {
    command = "aws cloudfront create-invalidation --distribution-id ${aws_cloudfront_distribution.site.id} --paths '/*' --output text --query Invalidation.Id"
  }
}
