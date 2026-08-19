config {
  disabled_by_default = false
}

# Built-in ruleset — no download required, so CI stays hermetic and green.
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

# Provider-specific checks, fetched by `tflint --init`. Pinned to the latest
# release (github.com/terraform-linters/tflint-ruleset-aws/releases); bump
# deliberately.
plugin "aws" {
  enabled = true
  version = "0.48.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}
