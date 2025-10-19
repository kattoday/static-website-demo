provider "aws" {
  region = "eu-west-2"
}

variable "region" {
  default = "eu-west-2"
}

resource "random_id" "suffix" {
  byte_length = 4
}

# --- S3 Bucket ---
resource "aws_s3_bucket" "website_bucket" {
  bucket        = "streammetrics-website-demo-${random_id.suffix.hex}"
  force_destroy = true
}

# --- Website Configuration ---
resource "aws_s3_bucket_website_configuration" "website_config" {
  bucket = aws_s3_bucket.website_bucket.id

  index_document {
    suffix = "index.html"
  }
}

# --- Upload website file ---
resource "aws_s3_object" "website_index" {
  bucket       = aws_s3_bucket.website_bucket.id
  key          = "index.html"
  source       = "website/index.html"
  content_type = "text/html"
}

# --- CloudFront Distribution ---
resource "aws_cloudfront_origin_access_identity" "oai" {
  comment = "OAI for StreamMetricsLite website"
}

resource "aws_cloudfront_distribution" "website_cdn" {
  enabled             = true
  is_ipv6_enabled     = true
  comment             = "StreamMetricsLite Static Website CDN"
  default_root_object = "index.html"

  origin {
    domain_name = aws_s3_bucket.website_bucket.bucket_regional_domain_name
    origin_id   = "S3-${aws_s3_bucket.website_bucket.id}"

    s3_origin_config {
      origin_access_identity = aws_cloudfront_origin_access_identity.oai.cloudfront_access_identity_path
    }
  }

  default_cache_behavior {
    allowed_methods  = ["GET", "HEAD"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "S3-${aws_s3_bucket.website_bucket.id}"

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }

    viewer_protocol_policy = "redirect-to-https"
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  tags = {
    Environment = "Dev"
  }
}

# --- S3 Bucket Policy for OAI ---
resource "aws_s3_bucket_policy" "bucket_policy" {
  bucket = aws_s3_bucket.website_bucket.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "GrantCloudFrontAccess"
        Effect    = "Allow"
        Principal = {
          AWS = aws_cloudfront_origin_access_identity.oai.iam_arn
        }
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.website_bucket.arn}/*"
      }
    ]
  })
}

# --- Outputs ---
output "cloudfront_url" {
  value       = aws_cloudfront_distribution.website_cdn.domain_name
  description = "CloudFront URL for your static website"
}
