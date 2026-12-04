# DNS with Cloudflare and AWS

Tutorials on how DNS behaves for workloads on AWS when the public domain is managed
in Cloudflare, built in the Jakarta Region (`ap-southeast-3`). Each use case has its
own folder with the infrastructure code in `terraform/`. These labs have no
application code: the evidence is what `dig` and `curl` print.

| Use case | What it shows |
| --- | --- |
| [dns-query-path](dns-query-path/) | Who answers a DNS query from a laptop and from an EC2 instance inside a VPC, and what the two VPC DNS attributes do |
| [cloudflare-to-alb](cloudflare-to-alb/) | A name in a Cloudflare zone pointed at an Application Load Balancer over HTTPS, as DNS only and as proxied |
