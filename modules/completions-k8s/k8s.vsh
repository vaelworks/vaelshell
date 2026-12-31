// completions-k8s: Docopt completion pack for `kubectl`.
// Import this module (see ../README.md), then call
// register-k8s-completions() (importing also auto-registers). <resource>
// completes from a built-in list; <namespace>/<pod>/<context> resolvers
// return [] when kubectl or the cluster is unavailable.

let kubectl_docopt_text = <<DOC
Usage:
  kubectl get <resource> [options]
  kubectl describe <resource> [<name>]
  kubectl apply [options] <file>
  kubectl delete <resource> [<name>] [options]
  kubectl logs [options] <pod>
  kubectl exec [options] <pod> <command>
  kubectl port-forward <pod> <port>
  kubectl config [options]
  kubectl config use-context <context>
  kubectl config get-contexts [options]
  kubectl rollout [options]
  kubectl rollout status <resource>
  kubectl rollout restart <resource>
  kubectl rollout history <resource>
  kubectl scale <resource> [options]
  kubectl top [options] [<resource>]
  kubectl events [options]
  kubectl explain <resource>
  kubectl ctx [options]
  kubectl ctx <context>

Options:
  -n <namespace>, --namespace=<namespace>  namespace to operate in
  --context=<context>    kubernetes context to use
  -o <format>, --output=<format>  output format (json, yaml, wide, name)
  -f <file>, --filename=<file>  file containing the resource to apply
  -w, --watch            watch for changes
  --all-namespaces       list objects across all namespaces
  -l <label>, --selector=<label>  label selector filter
  -A, --all              select all resources
  --dry-run=<mode>       print the object without sending it
DOC

export fn register-k8s-completions() bool {
  register-docopt-completer "kubectl" $kubectl_docopt_text --resolvers {
    "<resource>": { |ctx| ["pods", "services", "deployments", "nodes", "namespaces", "configmaps", "secrets", "ingresses", "jobs", "cronjobs", "statefulsets", "daemonsets", "replicasets", "persistentvolumeclaims", "events"] },
    "resource": { |ctx| ["pods", "services", "deployments", "nodes", "namespaces", "configmaps", "secrets", "ingresses", "jobs", "cronjobs", "statefulsets", "daemonsets", "replicasets", "persistentvolumeclaims", "events"] },
    "<namespace>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(kubectl get namespaces -o jsonpath="{.items[*].metadata.name}")
        let ws = $raw | split " "
        for w in $ws {
          if $w != "" { $out += $w }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "namespace": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(kubectl get namespaces -o jsonpath="{.items[*].metadata.name}")
        let ws = $raw | split " "
        for w in $ws {
          if $w != "" { $out += $w }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "<pod>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(kubectl get pods -o jsonpath="{.items[*].metadata.name}")
        let ws = $raw | split " "
        for w in $ws {
          if $w != "" { $out += $w }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "pod": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(kubectl get pods -o jsonpath="{.items[*].metadata.name}")
        let ws = $raw | split " "
        for w in $ws {
          if $w != "" { $out += $w }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "<context>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(kubectl config get-contexts -o name)
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "context": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(kubectl config get-contexts -o name)
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
  }
}

register-k8s-completions
