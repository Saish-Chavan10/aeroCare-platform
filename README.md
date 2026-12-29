# AeroCare — AI Aircraft Maintenance Platform (AWS EKS, Terraform & CI/CD)

Production-oriented DevOps implementation of the **AeroCare** aircraft maintenance platform deployed on **Amazon EKS (`ap-south-1`)**, integrating **Amazon Bedrock (`apac.amazon.nova-lite-v1:0`)** through IAM node role permissions without embedding static AWS keys in backend containers.

This repository covers the full lifecycle: containerized multi-stage builds, hardened Kubernetes workloads with HPA autoscaling, GitHub Actions CI/CD, custom modular **Terraform IaC** (with safe existing-resource imports), Free-Tier instance troubleshooting, and verified cloud teardown to prevent idle billing.

---

## Architecture Overview

```mermaid
flowchart TB
    Dev["Developer Push (main)"] --> GHA

    subgraph CI["GitHub Actions CI/CD"]
        GHA["DevSecOps · docker-push · deploy-to-eks<br/>(Gated by ENABLE_EKS_DEPLOY)"]
    end

    GHA -->|"Build & Push (Multi-Stage Non-Root)"| ECR

    subgraph REG["Amazon ECR (ap-south-1)"]
        ECR["maintenance-backend & maintenance-frontend<br/>AES256 · Scan on Push · Keep Last 5 Images"]
    end

    TF["Terraform IaC (hashicorp/aws v5.100.0)<br/>Custom Modules: vpc · ecr · eks"] -.->|"Provisions & Destroys"| VPC

    subgraph AWS["AWS Cloud (ap-south-1)"]
        subgraph VPC["VPC (10.0.0.0/16) + Internet Gateway"]
            subgraph EKS["Amazon EKS v1.37.4 (aerocare-cluster)<br/>2x c7i-flex.large (AL2023 x86_64) · ap-south-1a & 1b"]
                ELB_FE["Classic ELB (Frontend)"] --> FE["maintenance-frontend<br/>HPA: 2-4 Pods @ 70% CPU"]
                ELB_BE["Classic ELB (Backend)"] --> BE["maintenance-backend<br/>HPA: 2-4 Pods @ 60% CPU"]
                FE -.->|"API Request"| ELB_BE
                ADDONS["EKS Add-ons<br/>vpc-cni · kube-proxy · coredns · metrics-server"]
            end
        end

        IAM["Worker Node IAM Role<br/>bedrock:InvokeModel"]
        BEDROCK["Amazon Bedrock<br/>apac.amazon.nova-lite-v1:0"]
    end

    ECR -->|"Pull Images"| EKS
    GHA -->|"kubectl apply"| EKS
    BE -->|"No Static Keys in Pod"| IAM --> BEDROCK

    classDef ci fill:#1f2937,stroke:#60a5fa,color:#f9fafb,stroke-width:1.5px;
    classDef tf fill:#f5f3ff,stroke:#7c3aed,color:#111827,stroke-width:1.5px;
    classDef aws fill:#fff7ed,stroke:#f97316,color:#111827,stroke-width:1.5px;
    classDef k8s fill:#eff6ff,stroke:#2563eb,color:#111827,stroke-width:1.5px;
    classDef ai fill:#ecfdf5,stroke:#059669,color:#111827,stroke-width:1.5px;

    class Dev,GHA ci;
    class TF tf;
    class ECR,ELB_FE,ELB_BE,IAM aws;
    class FE,BE,ADDONS k8s;
    class BEDROCK ai;
```

> **Cost-aware lab tradeoff:** Public subnets with an Internet Gateway were used instead of NAT Gateways (which typically cost ~$32+/month per AZ) to keep lab infrastructure economical. Production deployments should place worker nodes in private subnets behind NAT Gateways or VPC endpoints.

---

## Key DevOps Upgrades Implemented

### 1. Containerization & Supply Chain (Upgrade 1)
- Converted backend and frontend to **multi-stage, non-root Dockerfiles**.
- Configured **Amazon ECR** repositories (`maintenance-backend`, `maintenance-frontend`) with `AES256` encryption, `scan_on_push = true`, and a lifecycle policy retaining the **last 5 images**.
- Automated builds and pushes via GitHub Actions (`.github/workflows/`), keeping deployment gated by the `ENABLE_EKS_DEPLOY` repository variable.

### 2. Kubernetes Hardening & Autoscaling (Upgrade 2)
- Added CPU/memory **requests and limits**, **readiness/liveness probes**, and container **`securityContext`** settings.
- Configured **`metrics-server`** (`v1beta1.metrics.k8s.io`) and **Horizontal Pod Autoscalers (HPA)**:
  - `maintenance-backend-hpa`: 2–4 replicas, target **60% CPU** (observed idle: `2m` CPU, `82Mi` RAM, `2%/60%`).
  - `maintenance-frontend-hpa`: 2–4 replicas, target **70% CPU** (observed idle: `1m` CPU, `2Mi–3Mi` RAM, `2%/70%`).
- Verified multi-AZ pod placement across both `ap-south-1a` and `ap-south-1b` with **0 restarts**.

### 3. Modular Terraform IaC & Lifecycle Management (Upgrade 4)
- Replaced manual `eksctl` cluster creation with **custom local Terraform modules** (`hashicorp/aws v5.100.0`, no third-party module wrappers):
  - `terraform/modules/vpc` — 2-AZ VPC, IGW, route tables, and Kubernetes ELB tags.
  - `terraform/modules/ecr` — ECR encryption, scan-on-push, and 5-image lifecycle policy.
  - `terraform/modules/eks` — Control plane (`API_AND_CONFIG_MAP`), IAM roles, least-privilege Bedrock `InvokeModel` inline policy, managed node group, and EKS add-ons (`vpc-cni`, `kube-proxy`, `coredns`, `metrics-server`).
- Used Terraform 1.5+ **declarative `import` blocks** to adopt pre-existing ECR repositories safely (`Plan: 2 to import, 22 to add, 2 to change, 0 to destroy`) without replacing images.
- Executed a safe **FinOps teardown**: deleted Kubernetes `LoadBalancer` services first (preventing orphaned Classic ELBs from blocking VPC destruction), detached `module.ecr` from state to protect pushed images (`terraform state rm module.ecr`), ran `terraform destroy`, and verified zero lingering clusters, load balancers, NAT gateways, EIPs, or EBS volumes.

---

## Real Engineering Issues Solved

| Issue | Root Cause | Resolution |
|---|---|---|
| `t3.medium` node group `CREATE_FAILED` (`InvalidParameterCombination`) | AWS Free Plan restricted non-eligible instance types during EC2 launch. | Queried `describe-instance-types` with `free-tier-eligible=true`, filtered for `x86_64` to match built container images and AL2023 AMI, avoided `1–2 GiB` micros/smalls, and switched to **`c7i-flex.large`** (`2 vCPU`, `4096 MiB` RAM). Replaced only the tainted node group in **`1m 18s`** without recreating VPC or EKS control plane. |
| Existing ECR repos collided with Terraform apply | `maintenance-backend` and `maintenance-frontend` were pre-created before IaC adoption. | Adopted both repos via temporary declarative `import` blocks; later detached via `terraform state rm module.ecr` prior to `terraform destroy` so `force_delete = false` wouldn't block teardown. |
| `eksctl delete` timed out mid-run (`[::1]:53 i/o timeout`) + `TerminationProtection` error | Local DNS drop interrupted sequential `eksctl` steps; CloudFormation lock blocked direct stack deletion. | Confirmed nodegroup stack was already deleted server-side, disabled termination protection via `aws cloudformation update-termination-protection --no-enable-termination-protection`, deleted `eksctl-aerocare-cluster-cluster`, and verified empty AWS resources. |
| Orphaned ELB risk on `terraform destroy` | Terraform does not track Classic ELBs provisioned dynamically by Kubernetes `Service` objects. | Deleted `maintenance-backend` and `maintenance-frontend` services first, confirmed empty `elb` and `elbv2` outputs, then ran `terraform destroy`. |

---

## Repository Structure

```text
.
├── backend/                   # FastAPI + Amazon Bedrock API & multi-stage Dockerfile
├── frontend/                  # Vite/React dashboard & multi-stage Dockerfile
├── kubernetes/                # Hardened Deployments, Services, and HPAs
├── terraform/
│   ├── versions.tf            # Terraform >= 1.5.0, hashicorp/aws ~> 5.40 (locked v5.100.0)
│   ├── variables.tf           # Region, CIDR, subnets, EKS sizing (c7i-flex.large)
│   ├── main.tf                # Wires vpc, ecr, and eks modules
│   ├── outputs.tf             # VPC ID, ECR URLs, cluster endpoint, kubectl command
│   ├── terraform.tfvars.example
│   └── modules/
│       ├── vpc/
│       ├── ecr/
│       └── eks/
├── .github/workflows/         # DevSecOps.yml, docker-push.yml, deploy-to-eks.yml
└── docs/images/               # Live verification screenshots
```

---

## Running Terraform Locally

```bash
cd terraform
terraform fmt -recursive
terraform init
terraform validate
terraform plan
```

To tear down safely without leaving orphaned load balancers:

```bash
kubectl delete svc maintenance-backend maintenance-frontend
# Wait ~45s and confirm aws elb / elbv2 describe-load-balancers return []
terraform destroy
```

---

## Verification Proof (`docs/images/`)

| Stage | Screenshots |
|---|---|
| **Live App & API** | [Dashboard](docs/images/01-live-dashboard.png) · [Prediction Report](docs/images/02-prediction-report.png) · [Backend Swagger](docs/images/03-backend-swagger.png) |
| **Baseline EKS & ECR** | [kubectl Status](docs/images/04-eks-kubectl-status.png) · [AWS EKS Cluster](docs/images/05-aws-eks-cluster.png) · [AWS ECR Repos](docs/images/06-aws-ecr-repos.png) |
| **GitHub Actions CI/CD** | [Green Pipeline](docs/images/07-gha-pipeline-green.png) · [Deploy Logs](docs/images/08-gha-deploy-logs.png) |
| **Hardening & Terraform IaC** | [K8s Hardening & HPA](docs/images/09-k8s-hardening-hpa.png) · [Terraform Apply & Outputs](docs/images/10-terraform-apply-outputs.png) · [Terraform EKS Live Pods](docs/images/11-terraform-eks-live-pods.png) |

---

## Future Production Enhancements (Not Currently Deployed)

Kept out of this lab baseline to avoid unnecessary cost and complexity; recommended for multi-engineer production deployments:
- **GitHub Actions OIDC (`sts:AssumeRoleWithWebIdentity`):** Replace static `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` with short-lived STS tokens and scoped IAM trust policies (an initial OIDC migration was reverted to keep this baseline simple).
- **EKS Pod Identity / IRSA:** Scope Bedrock permissions strictly to the backend ServiceAccount rather than the worker node IAM role.
- **Private Worker Subnets + VPC Endpoints:** Move EC2 worker nodes off public subnets.
- **Observability Stack:** CloudWatch Logs with 7-day retention and `ERROR` metric filters/alarms, plus `kube-prometheus-stack` with persistent storage via the EBS CSI driver.
- **Remote Terraform State:** S3 backend with state locking (e.g., DynamoDB or S3 native lockfile) for team collaboration.

---

*Note: Live AWS compute resources were destroyed after verification to maintain zero idle billing.*