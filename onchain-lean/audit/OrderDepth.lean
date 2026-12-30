import OrderClose

/-! Two test fixtures for the *same* handler parameterized by invocation height.
Use direct only for a top-level signed instruction and nested only with OrderCaller.
Neither ELF reads the actual runtime height. Neither is a deployment artifact. -/
namespace OrderDepth
open LeanSVM

def direct (input : Ptr) : SolanaM Unit := Program.OrderClose.run input 1
def nested (input : Ptr) : SolanaM Unit := Program.OrderClose.run input 2

end OrderDepth
