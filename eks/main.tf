module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.0.6"

  name               = var.cluster_name
  kubernetes_version = "1.33"

  endpoint_public_access                   = true
  enable_cluster_creator_admin_permissions = true

  addons = {

    coredns = {
      after_cluster_creation = true
    }

    eks-pod-identity-agent = {
      before_cluster_creation = true
    }

    kube-proxy = {
      after_cluster_creation = true
    }

    vpc-cni = {
      before_cluster_creation = true
    }

  }

  vpc_id                   = var.vpc_id
  subnet_ids               = var.vpc_private_subnets
  control_plane_subnet_ids = var.vpc_infra_subnets


  eks_managed_node_groups = {
    karpenter = {
      ami_type       = "BOTTLEROCKET_x86_64"
      # instance_types = ["m5.large"]
      instance_types = ["t3.small"]

      min_size     = 2
      max_size     = 3
      desired_size = 2

      labels = {
        "karpenter.sh/controller" = "true"
      }

      iam_role_additional_policies = {
        AmazonSSMManagedInstanceCore = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
      }
      
    }
  }
  

  node_security_group_tags = {
    "karpenter.sh/discovery" = var.cluster_name
  }

}
