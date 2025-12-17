locals {
  region       = "us-east-1"
  region_alias = "virginia"
  cluster_name = "Saint-EKS"
  vpc_name     = "Saint-EKS VPC"
}

provider "aws" {
  region = local.region
  # alias  = local.region_alias
}

module "vpc" {
  source       = "./vpc"
  cluster_name = local.cluster_name
  vpc_name     = local.vpc_name
}

module "eks" {
  source              = "./eks"
  cluster_name        = local.cluster_name
  vpc_id              = module.vpc.vpc_id
  vpc_private_subnets = module.vpc.vpc_private_subnets
  vpc_public_subnets  = module.vpc.vpc_public_subnets
  vpc_infra_subnets   = module.vpc.vpc_intra_subnets
}

module "karpenter" {
  source                             = "./karpenter"
  region                             = local.region
  cluster_name                       = local.cluster_name
  cluster_endpoint                   = module.eks.cluster_endpoint
  cluster_certificate_authority_data = module.eks.cluster_certificate_authority_data
}


module "metrics_server" {
  source                             = "./metrics_server"
  cluster_name                       = local.cluster_name
  cluster_endpoint                   = module.eks.cluster_endpoint
  cluster_certificate_authority_data = module.eks.cluster_certificate_authority_data
}

module "aws_lbc" {
  source                             = "./aws_lbc"
  cluster_name                       = local.cluster_name
  cluster_endpoint                   = module.eks.cluster_endpoint
  cluster_certificate_authority_data = module.eks.cluster_certificate_authority_data
  region                             = local.region
  vpc_id                             = module.vpc.vpc_id
}

module "nginx_ingress" {
  source                             = "./nginx_ingress"
  cluster_name                       = local.cluster_name
  cluster_endpoint                   = module.eks.cluster_endpoint
  cluster_certificate_authority_data = module.eks.cluster_certificate_authority_data
}

module "ebs_csi_driver" {
  source       = "./ebs_csi_driver"
  cluster_name = local.cluster_name
}

module "efs_csi_driver" {
  source                              = "./efs_csi_driver"
  cluster_name                        = local.cluster_name
  cluster_endpoint                    = module.eks.cluster_endpoint
  cluster_certificate_authority_data  = module.eks.cluster_certificate_authority_data
  vpc_id                              = module.vpc.vpc_id
  vpc_private_subnets                 = module.vpc.vpc_private_subnets
}

