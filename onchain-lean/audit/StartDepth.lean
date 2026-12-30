import OrderStart

/-! Synthetic comparison only. See F074 for the missing runtime binding. -/
namespace StartDepth
open LeanSVM

def direct (input : Ptr) : SolanaM Unit := Program.OrderStart.run input 1
def nested (input : Ptr) : SolanaM Unit := Program.OrderStart.run input 2

end StartDepth
