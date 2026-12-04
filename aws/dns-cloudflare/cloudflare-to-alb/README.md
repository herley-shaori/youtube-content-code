# A Cloudflare name pointed at an Application Load Balancer over HTTPS

The domain is managed in Cloudflare and the application runs on AWS. One CNAME in
the Cloudflare zone connects the two. The lab builds that connection end to end and
then flips a single switch on the record, the proxy status, to show both ways a
visitor can reach the application:

- **DNS only.** Cloudflare only answers the DNS question. The visitor connects
  straight to the load balancer.
- **Proxied.** Cloudflare answers with its own address, receives the visitor, and
  opens a second connection to the load balancer.

The load balancer returns a fixed response, so there is no instance behind it. The
certificate comes from AWS Certificate Manager (ACM) and is validated with a CNAME in
the Cloudflare zone.

## Video

Not published yet.

## Prerequisites

- Terraform 1.10 or newer.
- An AWS account and permission to create VPC, Elastic Load Balancing and ACM
  resources.
- A domain whose DNS zone is in Cloudflare, and an API token with Zone Read and DNS
  Edit on that zone.
- `dig` and `curl`.

## Folder contents

| Path | What it is |
| --- | --- |
| `terraform/main.tf` | VPC with two public subnets, the load balancer and its HTTPS listener, the ACM certificate, and the two Cloudflare records |
| `terraform/tests/` | Sanity tests that plan against mocked providers and never call AWS or Cloudflare |

## Configuration

```sh
cd terraform
cp terraform.tfvars.example terraform.tfvars
export TF_VAR_cloudflare_api_token="<your token>"
```

Fill in `account_id`, `aws_profile`, `cloudflare_zone_name` and `hostname`. Keep the
token out of every file; the variable is ephemeral, so Terraform does not store it in
state or in a plan file.

The load balancer is billed per hour for as long as the lab exists. The ACM
certificate itself is free. Remove the lab when you are done.

## How to run

```sh
terraform init
terraform validate
terraform test
terraform plan
```

Review the plan, then:

```sh
terraform apply                      # DNS only
terraform apply -var proxied=true    # proxied
```

The first apply takes about three minutes. Most of that is the load balancer; the
certificate is usually issued within a minute of the validation record appearing.

## Expected result

**DNS only.**

```sh
dig app.example.com +short
curl -I https://app.example.com
```

`dig` prints the DNS name of the load balancer followed by its address, and `curl`
shows `server: awselb/2.0`. The certificate the visitor sees is the ACM certificate
for the name.

**Proxied.**

```sh
dig @1.1.1.1 app.example.com +short
curl -I https://app.example.com
```

`dig` now prints Cloudflare addresses and the name of the load balancer is no longer
visible. `curl` shows `server: cloudflare` and a `cf-ray` header. The certificate the
visitor sees is Cloudflare's edge certificate for the zone; the ACM certificate is
used on the second connection, from Cloudflare to the load balancer.

After switching, your own computer may keep the old answer for up to five minutes.
Asking a public resolver directly, as in `dig @1.1.1.1`, shows the change at once.

**The certificate belongs to the name.** Opening the DNS name of the load balancer
directly over HTTPS fails certificate verification, because the certificate is for
the hostname and not for the `elb.amazonaws.com` name:

```sh
curl -I "https://$(terraform output -raw alb_dns_name)"
```

## Clean up

```sh
terraform destroy
```

Run it from the same folder and with the same state. Terraform removes the listener
and the load balancer before the certificate, and removes both Cloudflare records.

## Notes and limitations

- This is learning material. The load balancer accepts HTTPS from anywhere so that
  the DNS only half works. A real application that should only be reached through
  Cloudflare needs more than this lab sets up.
- The SSL/TLS mode of the Cloudflare zone is not managed here, because it applies to
  the whole zone. With an ACM certificate on the load balancer, Full (strict) works.
- Every public certificate is recorded in Certificate Transparency logs. Deleting the
  certificate does not remove that record, so pick a hostname you are comfortable
  seeing there.
- ACM public certificates can only be used with AWS services such as Elastic Load
  Balancing. You cannot download one and install it elsewhere.
- Terraform state is kept on your own machine and is never committed.
