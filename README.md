# Highly Available Multi-AZ Web App on AWS

This is the first of five projects I'm building on my way to a cloud engineer role. I wanted to build the thing people mean when they say "highly available," a web app that stays up when a server dies or a whole data-center zone goes down, instead of just reading about it. So I built it by hand in the AWS console, tested it by breaking it on purpose, and tore it all down the same day so it wouldn't keep costing money.

Region: ca-central-1 (Canada Central). Built in June 2026.

## The problem I was solving

If you run a website on one server, it works fine right up until that server has a bad day, or the data center it lives in does. Then you're offline and there's nothing to do but wait.

The fix is to stop depending on any single thing. You run the app on two servers in two separate Availability Zones, which are physically separate data centers. You put a load balancer in front to spread the traffic. You let AWS replace a server automatically if one fails. And you run the database with a standby copy in the second zone. That is what this project is.

## How it's put together

![Architecture diagram](docs/architecture.png)

Traffic comes in through the load balancer, which is the only thing exposed to the internet. It passes requests to the web servers, which sit in private subnets with no public IP. The web servers are the only thing allowed to reach the database, which is also private (rds-sg only accepts traffic from web-sg). The demo page doesn't query it yet. The database is there to show the private, Multi-AZ data layer. The only way anything private reaches the internet is outbound, through the NAT gateway, for things like OS updates.

The firewall rules (security groups) are chained so each layer only trusts the layer in front of it. The internet can reach the load balancer. Only the load balancer can reach the web servers. Only the web servers can reach the database. They reference each other by group instead of by IP address, so the rules stay correct even as servers get created and destroyed.

| Piece | What it is |
|---|---|
| VPC | Two zones, two public and two private subnets, one NAT gateway |
| Security groups | Chained so the internet reaches alb-sg, alb-sg reaches web-sg, web-sg reaches rds-sg |
| Launch template | Amazon Linux 2023, t3.micro, a [boot script](web-template-user-data.sh) that installs Apache and serves an identity page |
| Auto Scaling Group | Runs across both private subnets, keeps 2 servers, can scale to 4 |
| Load balancer | Public-facing ALB on the two public subnets, forwards to the web servers |
| Database | RDS MySQL, Multi-AZ, private |
| Storage and monitoring | S3 bucket (locked down), CloudWatch dashboard, and a high-CPU alarm that emails me |

The web page each server shows reports its own instance ID and Availability Zone, pulled live from the server's metadata. That is what lets me see the load balancing happen. When I refresh the page, the ID and zone change as the load balancer sends me to a different server.

## Building it

The VPC laid out across both zones, with the public and private subnets:

![VPC](docs/screenshots/01-vpc-created.png)

The three security groups, chained so each layer only trusts the one in front of it:

![Security groups](docs/screenshots/02-security-groups.png)

The launch template that tells every new server what to be: Amazon Linux 2023, t3.micro, and the boot script:

![Launch template](docs/screenshots/03-launch-template.png)

The Auto Scaling Group running two servers across both zones:

![Auto Scaling Group](docs/screenshots/04-asg.png)

The load balancer, active and public-facing:

![Load balancer](docs/screenshots/05-alb.png)

Both servers registered behind the load balancer and passing health checks:

![Target health](docs/screenshots/06-target-health.png)

## Proof it works

Load balancing across zones. Same URL, refreshed. Served by a server in ca-central-1a one time and ca-central-1b the next. Different server, different zone:

![Served from zone A](docs/screenshots/07-browser-test-az-a.png)
![Served from zone B](docs/screenshots/07-browser-test-az-b.png)

Self-healing. This is the part I wanted to see for myself. I manually terminated one of the two servers to fake a failure. The site never went down, because the surviving server in the other zone kept serving it:

![Site stays up during the failure](docs/screenshots/09-self-healing-site-up.png)

Then the Auto Scaling Group noticed it was down a server and launched a replacement on its own, with no action from me:

![Self-healing activity log](docs/screenshots/10-self-healing-activity.png)

A few minutes later it was back to two healthy servers across both zones:

![Recovered to 2/2 healthy](docs/screenshots/11-self-healing-recovered.png)

Monitoring. CloudWatch dashboard tracking CPU and request count while I hit the site with a bunch of refreshes:

![CloudWatch dashboard](docs/screenshots/08-cloudwatch-dashboard.png)

## What I learned

- "Highly available" is not a setting you turn on. It is a decision to put two of everything in two separate places and then actually prove one can carry the load alone. Terminating a live server and watching the site stay up made that click for me in a way reading never did.
- The load balancer and the Auto Scaling Group do two different jobs. The load balancer stops sending traffic to a dead server. The Auto Scaling Group is what builds a new one. I had assumed the load balancer did both until I watched them work.
- Public versus private subnet placement is the core security decision. Only the load balancer belongs in public. Everything else sits private and only reaches out through the NAT gateway.
- Chaining security groups to each other instead of to IP addresses is what keeps the whole thing working while servers come and go with changing IPs.
- In the real world you do not sit watching a console to catch a server shutting down. You subscribe to the event with SNS or EventBridge, and if you need to clean up before it dies, you use a lifecycle hook that pauses the shutdown until you are ready. That is the next thing I want to build.
- The NAT gateway and the Multi-AZ database are where the money is. Knowing which resources bill by the hour, and killing those first when you tear down, matters just as much as knowing how to build them.

## Cost and cleanup

This is not free-tier. It bills real money from the moment it is running, roughly 18 to 20 cents an hour, mostly the NAT gateway and the Multi-AZ database. I built it and tore it all down in the same session for well under a dollar. I deleted everything afterward in this order: database, then NAT gateway, then load balancer, then Auto Scaling Group, then the servers, then the VPC, then the leftover pieces. I kept a $10 budget alarm running the whole time as a backstop.
