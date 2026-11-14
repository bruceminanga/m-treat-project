locals {
  environment = "dev"
}

# ==============================================================================
# 1. Network Layer (VPC, Multi-AZ Subnets, NAT Gateway)
# ==============================================================================
module "vpc" {
  source                 = "../../modules/vpc"
  environment            = local.environment
  enable_nat_gateway     = true
  vpc_cidr               = "10.0.0.0/16"
  public_subnet_a_cidr   = "10.0.1.0/24"
  public_subnet_b_cidr   = "10.0.2.0/24"
  private_subnet_a_cidr  = "10.0.10.0/24"
  private_subnet_b_cidr  = "10.0.20.0/24"
}

# ==============================================================================
# 2. Storage Layer (S3 Media Storage)
# ==============================================================================
module "s3" {
  source      = "../../modules/s3-secure-bucket"
  environment = local.environment
  bucket_name = "my-app-media-storage-${local.environment}"
}

# ==============================================================================
# 3. Database Layer (AWS RDS PostgreSQL in Private Subnets)
# ==============================================================================
resource "aws_db_subnet_group" "this" {
  name       = "${local.environment}-db-subnet-group"
  subnet_ids = module.vpc.private_subnet_ids

  tags = {
    Name = "${local.environment}-db-subnet-group"
  }
}

resource "aws_security_group" "db" {
  name        = "${local.environment}-db-sg"
  description = "Allow inbound postgres traffic from within VPC"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description = "PostgreSQL"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.environment}-db-sg"
  }
}

resource "aws_db_instance" "postgres" {
  identifier             = "dev-postgres"
  engine                 = "postgres"
  engine_version         = "16"
  instance_class         = "db.t3.micro"
  allocated_storage      = 20
  db_name                = "mydb"
  username               = "myuser"
  password               = "stronglocalpassword"
  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.db.id]
  skip_final_snapshot    = true

  tags = {
    Name = "${local.environment}-rds-postgres"
  }
}

# ==============================================================================
# 4. Enterprise Kubernetes Cluster (AWS EKS)
# ==============================================================================
resource "aws_iam_role" "eks_cluster" {
  name = "${local.environment}-eks-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "eks_cluster_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  role       = aws_iam_role.eks_cluster.name
}

resource "aws_eks_cluster" "primary" {
  name     = "${local.environment}-m-treat-cluster"
  role_arn = aws_iam_role.eks_cluster.arn

  vpc_config {
    subnet_ids = concat(module.vpc.public_subnet_ids, module.vpc.private_subnet_ids)
  }

  depends_on = [
    aws_iam_role_policy_attachment.eks_cluster_policy,
    module.vpc
  ]

  tags = {
    Name = "${local.environment}-m-treat-cluster"
  }
}

# ==============================================================================
# 5. Application Load Balancer (Public Ingress Front Door)
# ==============================================================================
resource "aws_security_group" "alb" {
  name        = "${local.environment}-alb-sg"
  description = "Security Group for EKS Ingress Load Balancer"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description = "Allow HTTP from internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.environment}-alb-sg"
  }
}

resource "aws_lb" "primary" {
  name               = "${local.environment}-m-treat-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = module.vpc.public_subnet_ids

  tags = {
    Name = "${local.environment}-m-treat-alb"
  }
}

resource "aws_lb_target_group" "primary" {
  name_prefix = "${local.environment}-"
  port        = 32479
  protocol    = "HTTP"
  vpc_id      = module.vpc.vpc_id
  target_type = "ip"

  health_check {
    enabled  = true
    path     = "/"
    matcher  = "200-399"
    interval = 30
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_lb_target_group_attachment" "eks_ingress" {
  target_group_arn = aws_lb_target_group.primary.arn
  target_id        = "10.0.0.3"
  port             = 32479
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.primary.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.primary.arn
  }
}