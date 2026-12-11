# Orbit Hop

A one-tap arcade game in a single HTML page. You're a comet caught in orbit: tap, click or press
Space to break free and slingshot to the next planet. Gold stars are worth bonus points; miss a
planet and you drift off into the void. Planets get smaller and start moving as you climb.

No build step and no dependencies: open `site/index.html` in a browser to play.

## Deploy to AWS

`deploy.sh` puts `site/` in a private S3 bucket and serves it over HTTPS through CloudFront
(Origin Access Control, so the bucket itself is never public). It needs the AWS CLI and credentials
with S3 and CloudFront permissions.

```bash
./deploy.sh
```

- Region defaults to `ap-southeast-2` (Sydney); override with `AWS_REGION=...`.
- Bucket name defaults to `orbit-hop-<account id>`; override with `BUCKET=...`.
- The first run creates the distribution and saves its id to `.deploy-state`; later runs just
  re-upload the files and clear the CloudFront cache. A new distribution takes about 5 minutes to go live.
