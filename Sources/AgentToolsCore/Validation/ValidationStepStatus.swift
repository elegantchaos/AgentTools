// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

/// Result status for each recorded validation step.
enum ValidationStepStatus: String {
  /// The step succeeded.
  case pass = "PASS"
  /// A previous passing step supplied the evidence for this request.
  case reused = "REUSED"

  /// The step failed.
  case fail = "FAIL"
  /// The step was skipped.
  case skip = "SKIP"
  /// The step was interrupted because a newer validation replaced this one.
  case stopped = "STOP"
}
