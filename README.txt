1. Apply all changes.
$ terraform Apply

2. Update kube config.
$ aws eks update-kubeconfig --name Saint-EKS

3. Apply karpenter nodepool.
$ kubectl apply -f karpenter/manifests/karpenter.yaml

4. Create pod for tests.
$ kubectl apply -f karpenter/manifests/inflate.yaml

5. Scale test pod.
$ kubectl scale deployment inflate --replicas=0


