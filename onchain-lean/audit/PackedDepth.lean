import PackedStart

/-! Synthetic comparison only. See F074 for the missing runtime binding. -/
namespace PackedDepth
open LeanSVM

def direct (input : Ptr) : SolanaM Unit := Program.PackedStart.run input 1
def nested (input : Ptr) : SolanaM Unit := Program.PackedStart.run input 2

end PackedDepth
