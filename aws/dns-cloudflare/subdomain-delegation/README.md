# One subdomain of a Cloudflare zone delegated to Route 53

The domain stays in Cloudflare. One subdomain of it, for example `aws.example.com`,
is handed over to Amazon Route 53, so that names under it can use what a plain record
cannot do. The lab builds the delegation and then three kinds of names inside it:

- **Weighted.** One name, two servers, answers split 90 to 10.
- **Failover.** One name that answers with the primary server while its health check
  passes, and with the secondary server when it does not.
- **Alias.** One name that follows an Application Load Balancer, with an ACM
  certificate validated by a record in the delegated zone.

The delegation itself is small: a public hosted zone in Route 53, and four NS records
for the subdomain in the Cloudflare zone, one per Route 53 name server.

## Video

Not published yet.

## Prerequisites

- Terraform 1.10 or newer.
- An AWS account and permission to create VPC, EC2, Elastic Load Balancing, ACM and
  Route 53 resources.
- A domain whose DNS zone is in Cloudflare, and an API token with Zone Read and DNS
  Edit on that zone.
- `dig` and `curl`.

## Folder contents

| Path | What it is |
| --- | --- |
| `terraform/main.tf` | The hosted zone and its NS records in Cloudflare, two small web servers with Elastic IPs, the weighted and failover records, the health check, and the load balancer with its alias record and certificate |
| `terraform/tests/` | Sanity tests that plan against mocked providers and never call AWS or Cloudflare |

## Configuration

```sh
cd terraform
cp terraform.tfvars.example terraform.tfvars
export TF_VAR_cloudflare_api_token="<your token>"
```

Fill in `account_id`, `aws_profile`, `cloudflare_zone_name` and `delegated_zone`. Keep
the token out of every file; the variable is ephemeral, so Terraform does not store it
in state or in a plan file.

The two instances, their Elastic IPs and the load balancer are billed per hour. A
hosted zone is billed per month, but Route 53 does not charge for one deleted within
12 hours of creation. Remove the lab when you are done.

## How to run

```sh
terraform init
terraform validate
terraform test
terraform plan
```

Review the plan, then:

```sh
terraform apply
```

The apply takes about three minutes, most of it the load balancer.

## Expected result

The examples use `aws.example.com` and put one name server of the hosted zone in a
variable:

```sh
NS=$(terraform output -json name_servers | python3 -c 'import json,sys;print(json.load(sys.stdin)[0])')
```

**Delegation.** The trace walks from the root to the Cloudflare name servers, which
refer the question to the four Route 53 name servers, which give the answer:

```sh
dig NS aws.example.com +short
dig +trace web.aws.example.com
```

**Weighted.** Ask a Route 53 name server directly, many times, and count:

```sh
for i in $(seq 1 100); do dig @$NS web.aws.example.com +short; done | sort | uniq -c
```

About 90 answers carry the address of server 1 and about 10 the address of server 2.
A resolver in between caches one answer for 60 seconds, so asking through a resolver
shows the same address over and over.

**Failover.** Stop the primary, then watch the name:

```sh
terraform apply -var primary_running=false
dig @$NS shop.aws.example.com +short
curl http://shop.aws.example.com
```

In a test run the answer moved to server 2 about one minute after the instance had
stopped, with no record changed by hand. `terraform apply` starts the primary again,
and the name moved back a little over a minute later.

The weighted name has no health check in this lab, so it keeps handing out the address
of a stopped server. That is the difference the failover name shows.

**Alias.**

```sh
dig @$NS app.aws.example.com
curl -I https://app.aws.example.com
```

`dig` prints addresses of the load balancer as plain A records, and `curl` shows
`server: awselb/2.0`.

**If the numbers look wrong.** Some networks intercept DNS over UDP port 53 and answer
from their own resolver, even when you name a server with `@`. The sign is a response
with the `ra` flag and without `aa` from a server that should be authoritative, a
weighted count of 100 to 0, or a trace that ends in `BAD (HORIZONTAL) REFERRAL`. Add
`+tcp` to the `dig` commands to reach the name server itself.

## Clean up

```sh
terraform destroy
```

Run it from the same folder and with the same state. Terraform removes the NS records
from the Cloudflare zone and deletes the hosted zone with every record in it.

## Notes and limitations

- This is learning material. The web servers accept HTTP from anywhere and have no
  certificate; only the load balancer serves HTTPS.
- Both servers sit in one Region. The failover here protects against one server
  stopping, not against a Region being unavailable.
- Cloudflare's proxy does not apply to names under the delegated subdomain. Those
  names are answered by Route 53, and visitors connect straight to AWS.
- Every public certificate is recorded in Certificate Transparency logs. Deleting the
  certificate does not remove that record, so pick names you are comfortable seeing
  there.
- A name that does not exist is remembered by resolvers too. The hosted zone's SOA
  record sets that time to 15 minutes, so a name asked for before its record exists
  can look missing for that long.
- Terraform state is kept on your own machine and is never committed.
