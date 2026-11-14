# M-TREAT Patient Registration System

A full-stack healthcare web application designed to streamline patient registration, medical records, and media uploads. Built with **Django REST Framework**, **React/Redux**, **Kubernetes (EKS)**, and **AWS cloud infrastructure** provisioned via **Terraform** and emulated locally at zero cost using **Floci**.

---

## 🏛️ Cloud Infrastructure & Kubernetes Architecture

The application's cloud infrastructure is written in **Terraform** (`VPC`, `EKS`, `RDS`, `ALB`, `S3`, `IAM`) and tested locally using **Floci** (an open-source AWS local emulator with Docker-backed EKS, RDS, and ELBv2 support). Workloads are deployed to Kubernetes using **Kustomize** (`base` + `overlays`) with zero-trust `NetworkPolicy` isolation.

```mermaid
flowchart TB
    Client["Clients / Browser"]

    subgraph AWS ["AWS Cloud (us-east-1)"]

        subgraph VPC ["VPC: dev-custom-vpc (10.0.0.0/16)"]
            IGW["Internet Gateway"]

            subgraph PublicSubnets ["Public Subnets (AZ-a: 10.0.1.0/24 | AZ-b: 10.0.2.0/24)"]
                ALB["Application Load Balancer<br/>(dev-m-treat-alb)"]
                NAT["NAT Gateway + EIP"]
            end

            subgraph PrivateSubnets ["Private Subnets (AZ-a: 10.0.10.0/24 | AZ-b: 10.0.20.0/24)"]
                subgraph EKS ["AWS EKS Cluster (dev-m-treat-cluster / k3s)"]
                    Ingress["NGINX Ingress Controller<br/>(/api, /admin, /static -> Backend | / -> Frontend)"]
                    Frontend["Frontend Pods (React SPA + Hardened Nginx)<br/>Non-root UID 10001 | ReadOnly RootFS | Port 8080"]
                    Backend["Backend Pods (Django REST API)<br/>Non-root | Zero-Trust NetworkPolicies | Port 8000"]
                end

                RDS[("AWS RDS PostgreSQL 16<br/>dev-postgres (db: mydb)<br/>Isolated DB Security Group :5432")]
            end

            %% Traffic Flow
            Client -->|"HTTP: 80 / HTTPS: 443"| IGW
            IGW --> ALB
            IGW --> NAT
            ALB -->|"Target Group -> NodePort 32479"| Ingress
            Ingress -->|"/"| Frontend
            Ingress -->|"/api, /admin, /static"| Backend
            Backend -->|"PostgreSQL TCP"| RDS
            PrivateSubnets -.->|"Outbound Internet"| NAT
        end

        subgraph S3Service ["AWS S3 Storage"]
            S3[("S3 Bucket: my-app-media-storage-dev<br/>- AES256 Encryption<br/>- Public Access Blocked<br/>- CORS & Multipart Lifecycle")]
        end

        Backend -.->|"Phase 2: IRSA + django-storages"| S3
    end
```

### Architecture Highlights

* **VPC & Multi-AZ Networking:** Custom `10.0.0.0/16` VPC spanning two Availability Zones (`us-east-1a`, `us-east-1b`) with public subnets for edge load balancing and private subnets for compute and data tiers.
* **Enterprise Kubernetes (EKS):** Provisioned via Terraform (`aws_eks_cluster`) and deployed using Kustomize overlays (`kubernetes/overlays/dev`) with `ResourceQuota`, `LimitRange`, and path-based routing via `ingress-nginx`.
* **Managed Database (RDS):** PostgreSQL 16 provisioned in private subnets (`aws_db_instance`) protected by a dedicated DB subnet group and VPC-scoped security group (`dev-db-sg`).
* **Container Hardening & Zero-Trust Networking:**
  * Frontend runs as an unprivileged multi-stage Nginx container (UID `10001`, `readOnlyRootFilesystem: true`, dropped Linux capabilities).
  * Namespace traffic is governed by a default-deny-all Kubernetes `NetworkPolicy` with explicit ingress/egress allowlists.
* **Storage:** Hardened S3 bucket configured with AES-256 encryption, public access blocking, CORS policies, and automated multipart upload cleanup.

---

## 🚀 Local Cloud Simulation Setup (Floci + EKS + RDS)

To run the full AWS + Kubernetes stack locally without incurring cloud charges:

### 1. Start Floci (Local AWS Emulator)

```bash
docker run -d --name floci \
  -p 4566:4566 \
  -p 8080:80 \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -u root \
  --security-opt label=disable \
  -e FLOCI_SECURITY_ALLOW_UNSAFE_NETWORK_EXPOSURE=true \
  floci/floci:latest
```

> **Note:** Includes port `8080:80` for the ALB listener and `--security-opt label=disable` for SELinux hosts such as Fedora.  
> **Web Console:** [http://localhost:4566/_floci/ui](http://localhost:4566/_floci/ui)

### 2. Provision AWS Infrastructure (VPC, RDS, EKS, ALB, S3)

```bash
cd terraform/environments/dev
tflocal init
tflocal apply
```

> **Tip:** Alternatively, use plain `terraform` or `lstk terraform` with provider endpoints pointing to `http://localhost:4566`.

### 3. Connect `kubectl` to the Local EKS (k3s) Cluster

```bash
docker exec floci-aws-eks-dev-m-treat-cluster cat /etc/rancher/k3s/k3s.yaml \
  | sed 's/127.0.0.1:6443/127.0.0.1:6500/g' > ~/.kube/config

kubectl get nodes
```

### 4. Build & Load Container Images

```bash
# From project root
docker build -t everyday-is-devops-day-frontend:sha-a123 ./frontend
docker build -f backend/Dockerfile.dev -t everyday-is-devops-day-backend:v4 .

docker save everyday-is-devops-day-frontend:sha-a123 | docker exec -i floci-aws-eks-dev-m-treat-cluster ctr images import -
docker save everyday-is-devops-day-backend:v4 | docker exec -i floci-aws-eks-dev-m-treat-cluster ctr images import -
```

### 5. Deploy Kubernetes Workloads & Ingress

```bash
# Install NGINX Ingress Controller
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.12.1/deploy/static/provider/baremetal/deploy.yaml

# Deploy dev overlay manifests
kubectl apply -k kubernetes/overlays/dev
```

> **Note:** If recreating the cluster from scratch, patch `ingress-nginx-controller` or verify its NodePort (`kubectl get svc -n ingress-nginx`) and EKS node IP (`10.0.0.x`), and ensure your `NetworkPolicy` allows egress to the RDS endpoint (`172.17.0.3:7001`).

### 6. Access the Application

* **Via Terraform ALB:** Append `:8080` to the `website_url` output (plain `http://`).
* **Via Ingress directly:** `http://<eks-node-ip>:<ingress-nodeport>` (e.g., `http://172.17.0.7:32479`).

---

## 💻 Rapid Local App Development (Docker Compose)

For day-to-day code changes with Vite Hot Module Replacement (HMR):

```bash
docker compose up --build
```

* **Frontend (Vite):** [http://localhost:5173](http://localhost:5173)
* **Backend (Django):** [http://localhost:8000](http://localhost:8000)
* **Database (PostgreSQL):** `localhost:5432`

---

## 📁 Project Structure

```text
├── .github/          # GitHub Actions CI/CD workflows
├── accounts/         # Django app: Authentication & JWT user management
├── backend/          # Django core settings, WSGI/ASGI & API routing
├── frontend/         # React + Redux + Vite frontend (multi-stage Nginx build)
├── kubernetes/       # Kustomize base & overlays (dev/staging/prod), ArgoCD, policies
├── patients/         # Django app: Patient registration & records
├── terraform/        # Infrastructure as Code (VPC, EKS, RDS, ALB, S3, IAM)
├── compose.yml       # Docker Compose for local hot-reload development
├── manage.py         # Django CLI entrypoint
├── README.md
└── requirements.txt  # Python backend dependencies
```

---

## 🗺️ Cloud Infrastructure Modules & Production Roadmap

### Phase 1: Core Infrastructure & Kubernetes Platform (Completed)

* ✅ **`modules/vpc` (Networking):** Dual-AZ `10.0.0.0/16` VPC separating public edge resources from private compute/database tiers with NAT Gateway outbound routing.
* ✅ **`modules/s3-secure-bucket` (Media Storage):** Hardened object storage (`my-app-media-storage-dev`) with AES-256 encryption, public access blocks, CORS, and lifecycle cleanup.
* ✅ **Managed RDS PostgreSQL (`aws_db_instance`):** Isolated PostgreSQL 16 database in private subnets with dedicated DB subnet group and security rules.
* ✅ **Enterprise EKS (`aws_eks_cluster`):** Local Kubernetes cluster running hardened non-root React/Nginx and Django pods behind `ingress-nginx` and zero-trust `NetworkPolicy` enforcement.
* ✅ **Application Load Balancer (`aws_lb`):** Public HTTP ingress routing external traffic to the cluster (`website_url` output).
* ✅ **`modules/ec2-app-server` (Legacy Single-VM Option):** Maintained as an alternate single-instance deployment module.
* ✅ **Terraform CI (GitHub Actions):** Automated formatting (terraform fmt), multi-environment validation (dev/prod), linting (TFLint), and IaC security scanning (Trivy) on every push and Pull Request.

### Phase 2: Production Hardening & AWS Enhancements (Roadmap)

* [ ] **S3 Media Integration (`django-storages` + EKS IRSA):** Wire Django media uploads to `my-app-media-storage-dev` using `django-storages` and `boto3`, authenticated via an IAM Role for Service Accounts (IRSA) bound to the backend Kubernetes `ServiceAccount` without static AWS credentials.
* [ ] **Production Django Runtime:** Dedicated `backend/Dockerfile` running multi-worker Gunicorn + `collectstatic` (`DEBUG=False`), replacing `manage.py runserver`.
* [ ] **Container Registry Automation (ECR):** Push images via GitHub Actions to AWS ECR (or Floci's local ECR on port `5100`) and pull automatically into EKS worker nodes (`aws_eks_node_group`).
* [ ] **Secrets Management (`aws_secretsmanager_secret`):** Store `SECRET_KEY` and RDS credentials in AWS Secrets Manager synced via External Secrets Operator instead of Kustomize literals.
* [ ] **TLS / HTTPS & Custom DNS:** Provision SSL certificates via AWS ACM on ALB port `443` with `HTTP→HTTPS` redirection and Route 53 DNS records, managed dynamically via the AWS Load Balancer Controller.
* [ ] **Async Workers & Event-Driven Media Processing:** Add SQS + DLQ for Celery background jobs, SES for patient email notifications, Lambda for S3 document validation, and CloudWatch centralized logging/alarms.