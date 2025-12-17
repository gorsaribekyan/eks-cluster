resource "aws_efs_file_system" "eks" {
  creation_token = "eks"

  performance_mode = "generalPurpose"
  throughput_mode  = "bursting"
  encrypted        = true

  # lifecycle_policy {
  #   transition_to_ia = "AFTER_30_DAYS"
  # }
}

data "aws_eks_cluster" "cluster" {
  name = var.cluster_name
}




data "tls_certificate" "eks" {
  url = data.aws_eks_cluster.cluster.identity[0].oidc[0].issuer
}

resource "aws_iam_openid_connect_provider" "eks" {
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.eks.certificates[0].sha1_fingerprint]
  url             = data.aws_eks_cluster.cluster.identity[0].oidc[0].issuer
}



resource "aws_efs_mount_target" "zone_a" {
  file_system_id  = aws_efs_file_system.eks.id
  subnet_id       = var.vpc_private_subnets[0]
  security_groups = [data.aws_eks_cluster.cluster.vpc_config[0].cluster_security_group_id]
}

# resource "aws_efs_mount_target" "zone_b" {
#   file_system_id  = aws_efs_file_system.eks.id
# #   subnet_id       = aws_subnet.private_zone2.id
#   subnet_id = var.vpc_private_subnets
#   security_groups = [data.aws_eks_cluster.cluster.vpc_config[0].cluster_security_group_id]
# }

data "aws_iam_policy_document" "efs_csi_driver" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    effect  = "Allow"

    condition {
      test     = "StringEquals"
      variable = "${replace(aws_iam_openid_connect_provider.eks.url, "https://", "")}:sub"
      values   = ["system:serviceaccount:kube-system:efs-csi-controller-sa"]
    }

    principals {
      identifiers = [aws_iam_openid_connect_provider.eks.arn]
      type        = "Federated"
    }
  }
}

resource "aws_iam_role" "efs_csi_driver" {
  name               = "${data.aws_eks_cluster.cluster.name}-efs-csi-driver"
  assume_role_policy = data.aws_iam_policy_document.efs_csi_driver.json
}

resource "aws_iam_role_policy_attachment" "efs_csi_driver" {
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEFSCSIDriverPolicy"
  role       = aws_iam_role.efs_csi_driver.name
}

resource "helm_release" "efs_csi_driver" {
  name = "aws-efs-csi-driver"

  repository = "https://kubernetes-sigs.github.io/aws-efs-csi-driver/"
  chart      = "aws-efs-csi-driver"
  namespace  = "kube-system"
  version    = "3.2.1"

  set = [
    {
      name  = "controller.serviceAccount.name"
      value = "efs-csi-controller-sa"
    },
    {
      name  = "controller.serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
      value = aws_iam_role.efs_csi_driver.arn
    }
  ]

  depends_on = [
    aws_efs_mount_target.zone_a,
    # aws_efs_mount_target.zone_b
  ]
}

# Optional since we already init helm provider (just to make it self contained)
# data "aws_eks_cluster" "eks_v2" {
#   name = data.aws_eks_cluster.cluster.name
# }

# # Optional since we already init helm provider (just to make it self contained)
# data "aws_eks_cluster_auth" "eks_v2" {
#   name = data.aws_eks_cluster.cluster.name
# }

provider "kubernetes" {
  host                   = var.cluster_endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.cluster.certificate_authority[0].data)
#   client_certificate     = base64decode(data.aws_eks_cluster.cluster.certificate_authority[0].data)
#   client_key             = base64decode(data.aws_eks_cluster.cluster.certificate_authority[0].data)
#   token                  = data.aws_eks_cluster.cluster.token
}

resource "kubernetes_storage_class_v1" "efs" {
  metadata {
    name = "efs"
  }

  storage_provisioner = "efs.csi.aws.com"

  parameters = {
    provisioningMode = "efs-ap"
    fileSystemId     = aws_efs_file_system.eks.id
    directoryPerms   = "700"
  }

  mount_options = ["iam"]

  depends_on = [helm_release.efs_csi_driver]
}














# provider "helm" {
#   kubernetes = {
#     host                   = var.cluster_endpoint
#     cluster_ca_certificate = base64decode(var.cluster_certificate_authority_data)
#     exec = {
#       api_version = "client.authentication.k8s.io/v1beta1"
#       command     = "aws"
#       args        = ["eks", "get-token", "--cluster-name", var.cluster_name]
#     }
#   }
# }

# data "aws_vpc" "this" {
#   id = var.vpc_id
# }

# resource "aws_security_group" "efs" {
#   name        = "${var.cluster_name}-efs"
#   description = "Allow NFS from within VPC"
#   vpc_id      = var.vpc_id

#   ingress {
#     description = "NFS from VPC"
#     from_port   = 2049
#     to_port     = 2049
#     protocol    = "tcp"
#     cidr_blocks = [data.aws_vpc.this.cidr_block]
#   }

#   egress {
#     from_port   = 0
#     to_port     = 0
#     protocol    = "-1"
#     cidr_blocks = [data.aws_vpc.this.cidr_block]
#   }
# }

# resource "aws_efs_file_system" "this" {
#   creation_token = var.cluster_name
#   encrypted      = true

#   tags = {
#     Name = "${var.cluster_name}-efs"
#   }
# }

# resource "aws_efs_mount_target" "this" {
#   for_each       = toset(var.vpc_private_subnets)
#   file_system_id = aws_efs_file_system.this.id
#   subnet_id      = each.key
#   security_groups = [
#     aws_security_group.efs.id
#   ]
# }

# resource "aws_efs_access_point" "apps" {
#   file_system_id = aws_efs_file_system.this.id

#   posix_user {
#     gid = 1000
#     uid = 1000
#   }

#   root_directory {
#     path = "/apps"

#     creation_info {
#       owner_gid   = 1000
#       owner_uid   = 1000
#       permissions = "0755"
#     }
#   }
# }

# data "aws_iam_policy_document" "efs_csi_assume" {
#   statement {
#     effect = "Allow"

#     principals {
#       type        = "Service"
#       identifiers = ["pods.eks.amazonaws.com"]
#     }

#     actions = [
#       "sts:AssumeRole",
#       "sts:TagSession"
#     ]
#   }
# }

# resource "aws_iam_role" "efs_csi_driver" {
#   name               = "${var.cluster_name}-efs-csi-driver"
#   assume_role_policy = data.aws_iam_policy_document.efs_csi_assume.json
# }

# resource "aws_iam_role_policy_attachment" "efs_csi_driver" {
#   role       = aws_iam_role.efs_csi_driver.name
#   policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEFSCSIDriverPolicy"
# }

# resource "aws_eks_pod_identity_association" "efs_csi_driver" {
#   cluster_name    = var.cluster_name
#   namespace       = "kube-system"
#   service_account = "efs-csi-controller-sa"
#   role_arn        = aws_iam_role.efs_csi_driver.arn
# }

# resource "helm_release" "efs_csi_driver" {
#   name             = "aws-efs-csi-driver"
#   repository       = "https://kubernetes-sigs.github.io/aws-efs-csi-driver"
#   chart            = "aws-efs-csi-driver"
#   namespace        = "kube-system"
#   create_namespace = false

#   values = [
#     yamlencode({
#       controller = {
#         serviceAccount = {
#           create = false
#           name   = "efs-csi-controller-sa"
#         }
#       }
#       node = {
#         serviceAccount = {
#           create = false
#           name   = "efs-csi-node-sa"
#         }
#       }
#       storageClasses = [
#         {
#           name = "efs-sc"
#           annotations = {
#             "storageclass.kubernetes.io/is-default-class" = "false"
#           }
#           parameters = {
#             provisioningMode = "efs-ap"
#             fileSystemId     = aws_efs_file_system.this.id
#             directoryPerms   = "700"
#           }
#           reclaimPolicy     = "Delete"
#           volumeBindingMode = "Immediate"
#         }
#       ]
#     })
#   ]
# }


