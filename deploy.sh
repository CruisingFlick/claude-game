#!/usr/bin/env bash
# Deploys site/ to a private S3 bucket served over HTTPS by CloudFront (Origin Access Control).
# Re-running it just re-uploads the files and invalidates the cache.
set -euo pipefail
cd "$(dirname "$0")"

REGION="${AWS_REGION:-ap-southeast-2}"
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
BUCKET="${BUCKET:-orbit-hop-$ACCOUNT}"
STATE=.deploy-state   # remembers the CloudFront distribution id

if ! aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
  echo "Creating bucket $BUCKET in $REGION"
  if [ "$REGION" = us-east-1 ]; then
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" >/dev/null
  else
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
      --create-bucket-configuration LocationConstraint="$REGION" >/dev/null
  fi
  aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
fi

echo "Uploading site"
aws s3 sync site/ "s3://$BUCKET/" --delete --cache-control "public,max-age=300" --region "$REGION"

if [ -f "$STATE" ]; then
  DIST_ID=$(cat "$STATE")
else
  echo "Creating CloudFront distribution (first run only)"
  OAC_ID=$(aws cloudfront create-origin-access-control --origin-access-control-config \
    "Name=$BUCKET-oac,SigningProtocol=sigv4,SigningBehavior=always,OriginAccessControlOriginType=s3" \
    --query OriginAccessControl.Id --output text)
  cat > /tmp/dist.json <<EOF
{
  "CallerReference": "orbit-hop-$(date +%s)",
  "Comment": "Orbit Hop game",
  "Enabled": true,
  "DefaultRootObject": "index.html",
  "PriceClass": "PriceClass_All",
  "HttpVersion": "http2and3",
  "Origins": { "Quantity": 1, "Items": [{
    "Id": "s3", "DomainName": "$BUCKET.s3.$REGION.amazonaws.com",
    "OriginAccessControlId": "$OAC_ID",
    "S3OriginConfig": { "OriginAccessIdentity": "" } }] },
  "DefaultCacheBehavior": {
    "TargetOriginId": "s3", "ViewerProtocolPolicy": "redirect-to-https", "Compress": true,
    "CachePolicyId": "658327ea-f89d-4fab-a63d-7e88639e58f6" }
}
EOF
  DIST_ID=$(aws cloudfront create-distribution --distribution-config file:///tmp/dist.json \
    --query Distribution.Id --output text)
  echo "$DIST_ID" > "$STATE"
  aws s3api put-bucket-policy --bucket "$BUCKET" --policy "{
    \"Version\": \"2012-10-17\",
    \"Statement\": [{ \"Effect\": \"Allow\",
      \"Principal\": { \"Service\": \"cloudfront.amazonaws.com\" },
      \"Action\": \"s3:GetObject\", \"Resource\": \"arn:aws:s3:::$BUCKET/*\",
      \"Condition\": { \"StringEquals\": { \"AWS:SourceArn\": \"arn:aws:cloudfront::$ACCOUNT:distribution/$DIST_ID\" } } }]
  }"
fi

aws cloudfront create-invalidation --distribution-id "$DIST_ID" --paths "/*" >/dev/null
DOMAIN=$(aws cloudfront get-distribution --id "$DIST_ID" --query Distribution.DomainName --output text)
echo "Deployed: https://$DOMAIN  (a brand-new distribution takes ~5 minutes to go live)"
