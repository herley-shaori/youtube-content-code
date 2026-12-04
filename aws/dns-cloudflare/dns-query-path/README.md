# Who answers a DNS query, from a laptop and from inside a VPC

The same question, `dig <a public name>`, is asked from two places: a laptop on the
internet and an EC2 instance inside a VPC. The answer is the same. What differs is
who was asked. On the laptop it is whatever resolver the network hands out. Inside
the VPC it is the Route 53 Resolver, which every VPC has at its network address plus
two.

The lab also shows what the two DNS attributes of a VPC do:

- `enableDnsSupport` decides whether instances may ask the Route 53 Resolver at all.
- `enableDnsHostnames` decides whether an instance with a public IP gets a public DNS
  name.

## Video

Not published yet.

## Prerequisites

- Terraform 1.10 or newer.
- AWS CLI version 2 and the
  [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html),
  to open a shell on the instance without SSH.
- `dig` on your own computer, for the laptop half of the comparison.
- An AWS account and permission to create VPC, EC2 and IAM resources.

## Folder contents

| Path | What it is |
| --- | --- |
| `terraform/main.tf` | VPC, one public subnet, a client instance with no inbound rule, and its Session Manager role |
| `terraform/tests/` | Sanity tests that plan against a mocked provider and never call AWS |

## Configuration

```sh
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Fill in `account_id` and `aws_profile`. The Region defaults to `ap-southeast-3`.

One `t4g.nano` instance with a public IPv4 address runs for as long as the lab
exists. That costs about one US cent per hour. Remove the lab when you are done.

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
aws ssm start-session --target "$(terraform output -raw client_instance_id)"
```

## Expected result

Use any public name you like in place of `example.com`.

**From your laptop:**

```sh
dig example.com
```

The `SERVER` line at the bottom names the resolver your network uses, and the flags
include `ra` (recursion available).

**From the instance:**

```sh
cat /etc/resolv.conf
dig example.com
```

`resolv.conf` holds `nameserver 10.0.0.2`, and the `SERVER` line of `dig` shows
`10.0.0.2`: the Route 53 Resolver at the VPC network address plus two. The answer
section matches the one on the laptop.

**Straight to the authoritative name server.** Find the name servers of the zone,
then ask one of them directly from the instance:

```sh
dig NS example.com +short
dig @<one of those name servers> example.com
```

The flags now include `aa` (authoritative answer) and `dig` warns that recursion was
requested but is not available.

**With `enable_dns_support = false`.** Apply the change and run `dig` on the
instance again:

```text
;; communications error to 10.0.0.2#53: timed out
;; no servers could be reached
```

The instance and the network are healthy; nothing answers at VPC+2 any more. Set the
variable back to `true` and `dig` recovers within seconds.

**With `enable_dns_hostnames = false`.** The public DNS name of the instance
(`ec2-<ip>.<region>.compute.amazonaws.com`) becomes empty, while `dig` from the
instance keeps working. Only the automatic name is gone.

## Clean up

```sh
terraform destroy
```

Run it from the same folder and with the same state.

## Notes and limitations

- This is learning material. The instance has a public IP so that it needs no NAT
  gateway; it accepts no inbound connection.
- Some networks intercept DNS on port 53. If a direct question to an authoritative
  name server from your laptop comes back with `ra` instead of `aa`, that is what
  happened; the instance in the VPC shows the real behaviour.
- Terraform state is kept on your own machine and is never committed.
