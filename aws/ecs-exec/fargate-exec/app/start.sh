#!/bin/sh
# Start script of the lab container. It writes the nginx configuration and the page,
# then starts nginx. Terraform passes this file to the stock nginx image as the
# container command, so the lab needs no image build and no image repository.
set -eu

cat > /etc/nginx/conf.d/default.conf <<'CONF'
server {
    listen 80;
    root /usr/share/nginx/html;

    location = /health {
        default_type text/plain;
        return 200 "ok\n";
    }
}
CONF

cat > /usr/share/nginx/html/index.html <<PAGE
<!doctype html>
<title>${APP_NAME}</title>
<h1>${APP_GREETING}</h1>
<p>Environment: ${APP_ENVIRONMENT}</p>
PAGE

exec nginx -g 'daemon off;'
