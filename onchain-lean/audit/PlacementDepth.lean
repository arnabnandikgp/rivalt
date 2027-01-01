import PlacementEntry

/-! Test images only. Both specialize the same rule under F074. -/
namespace PlacementDepth
open LeanSVM

def direct (input : Ptr) : SolanaM Unit := Program.PlacementEntry.run input 1
def nested (input : Ptr) : SolanaM Unit := Program.PlacementEntry.run input 2

end PlacementDepth
