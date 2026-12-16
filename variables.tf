variable "project" {
  description = "Short name of the product or company, used in names and the Project tag (lowercase, digits, hyphens)."
  type        = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}$", var.project))
    error_message = "Use 2-31 characters: lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "environment" {
  description = "Which environment this is: production, staging or development."
  type        = string
  validation {
    condition     = contains(["production", "staging", "development"], var.environment)
    error_message = "Use production, staging or development."
  }
}

variable "owner" {
  description = "Who answers for spend on what this kit manages: a team or a person's email. Goes in the Owner tag."
  type        = string
}

variable "cost_centre" {
  description = "Cost centre or budget line for the CostCentre tag, e.g. engineering."
  type        = string
  default     = "engineering"
}

variable "report_emails" {
  description = "Who gets the daily report. Each address must confirm the AWS subscription email once."
  type        = list(string)
  validation {
    condition     = length(var.report_emails) > 0
    error_message = "Give at least one email address."
  }
}

variable "regions" {
  description = "Regions to check, e.g. [\"ap-south-1\", \"ap-south-2\"]. [] means the region the kit is applied in."
  type        = list(string)
  default     = []
}

variable "stale_days" {
  description = "A non-production branch with auto-build on and no build for this many days is stale."
  type        = number
  default     = 30
  validation {
    condition     = var.stale_days >= 7 && var.stale_days <= 365
    error_message = "Use 7 to 365 days."
  }
}

variable "disable_stale_autobuild" {
  description = "Turn off auto-build and pull-request previews on stale branches (production branches are never touched; nothing is deleted). false only reports."
  type        = bool
  default     = false
}

variable "schedule" {
  description = "When the report runs (EventBridge Scheduler expression, Asia/Kolkata time)."
  type        = string
  default     = "cron(0 9 * * ? *)"
}

variable "extra_tags" {
  description = "More tags to add to everything this kit creates."
  type        = map(string)
  default     = {}
}
