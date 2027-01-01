import CrossDeficitPortfolio

/-! Opening a new market epoch is specific to an unrestricted row.
Already restricted rows retain their current status and epoch. -/
namespace Program.CrossDeficitPolicy
open LeanSVM

@[inline] def bump (status : UInt8) (old : Ptr) := if status == 0 then old+1 else old

@[inline] def allowed (status : UInt8) (policy epoch sequence : Ptr) (holds : UInt32) : Bool :=
  holds != 0xffffffff && (status != 0 || (policy != 0xffffffffffffffff && epoch != 0xffffffffffffffff)) &&
    sequence != 0xffffffffffffffff

@[inline] def write (risk : Ptr) (status : UInt8) (policy epoch sequence : Ptr) (holds : UInt32) :
    SolanaM Unit := do
  storeU8 risk 213 (if status == 0 then 1 else status)
  storeU64 risk 214 (bump status policy)
  storeU64 risk 222 (bump status epoch)
  storeU64 risk 230 (sequence+1)
  storeU32 risk 238 (holds+1)

@[noinline] def change (risk : Ptr) : SolanaM Unit := do
  let status ← loadU8 risk 213
  let policy ← loadU64 risk 214
  let epoch ← loadU64 risk 222
  let sequence ← loadU64 risk 230
  let holds ← loadU32 risk 238
  SolanaM.require (allowed status policy epoch sequence holds) 6010
  write risk status policy epoch sequence holds

end Program.CrossDeficitPolicy
