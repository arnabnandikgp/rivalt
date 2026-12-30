import BankFinalBody

namespace Program.BankFundRuntime
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundFinalAdmission FundFinalRoute
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {out : FundingWire.Final} {r : Raw}
open BankFinalize
open BankFinalizeResult
variable {a f x m : Raw} {c : RiskWire.Clock} {requested : Nat}
open GovernInput GovernLookup BankObserved BankOriginal
variable {d mp ap fp xp pid : Ptr}
open OwnerScratch GovernCheck BankFinalForm
open BankFinalBody

structure Base (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  serialized : BankObserved.Input s p xs len
  canonical : BankAlias.Canonical xs keys
  id : BankWire.program s p xs len = e.runtime.clearing
  passive : ∀ i, i < xs.length → (descriptor xs i).isDup = false →
    (descriptor xs i).owner = receiver s p xs len → (descriptor xs i).isExecutable = 0
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time

theorem data (h : Base s p xs len e keys) {i n : Nat} (idx : i < xs.length)
    (field : Field xs i n (receiver s p xs len)) : Data xs i n :=
  ⟨idx,field.width,h.passive i idx field.original field.owner⟩

structure Finalizer (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop extends Base s p xs len e keys where
  room : 808 ≤ s.stackSp.toNat
  service : Selected xs len (message s p xs len) → Body xs (receiver s p xs len) →
    Responses s (slots p xs) e (rows s p xs)

/- The cap is an initialization invariant, not an address response or a
check made on every successful path. Restrict it to the selected records. -/
def Configured (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  Selected xs len (message s p xs len) → Body xs (receiver s p xs len) →
    FundConfig.Valid (row s p xs 3)

theorem links (h : Finalizer s p xs 16 e keys) (sel : Selected xs 16 (message s p xs 16))
    (b : Body xs (receiver s p xs 16)) : BankFinalize.Input s p xs e := by
  have n := sel.1
  exact ⟨⟨h.serialized.wire,h.serialized.low,BankFinalBody.distinct n b⟩,n,h.id,sel.2.2,
    data h.toBase (by omega) b.domain,data h.toBase (by omega) b.market,
    data h.toBase (by omega) b.risk,data h.toBase (by omega) b.funding,
    data h.toBase (by omega) b.accumulator,h.room,h.aligned,h.slot,h.now,h.service sel b⟩

end Program.BankFundRuntime
