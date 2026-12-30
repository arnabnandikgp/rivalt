import BankActiveBody

namespace Program.BankActiveComplete
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open BankActiveInput GovernInput GovernCheck
variable {used : Nat} {w : SvmState}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m code : Ptr}
open BankActiveFront BankActiveChecks
open BankActiveRequired BankOriginal
open BankActiveAuthority

/-! Only the runtime supplies address matches, clock, canonical keys and
stack placement. Owned account data are non-executable. None of the
required widths, privileges, slot count or valid tags is an input. -/
structure Runtime (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  serialized : BankObserved.Input s p xs len
  canonical : BankAlias.Canonical xs keys
  id : BankWire.program s p xs len = e.runtime.clearing
  passive : ∀ i, i < xs.length → (descriptor xs i).isDup = false →
    (descriptor xs i).owner = receiver s p xs len → (descriptor xs i).isExecutable = 0
  room : 1312 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time
  service : 16 ≤ len → xs.length = 14 → (message s p xs len).take 8 = ActivateRoute.tag →
    Body xs (receiver s p xs len) → BankActiveBank.Calls s (ActivateRoute.slots p xs len) e (rows s p xs)

def Rule (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  16 ≤ len ∧ xs.length = 14 ∧ (message s p xs len).take 8 = ActivateRoute.tag ∧
    BankAlias.Distinct keys xs.length ∧ BankActivate.Rule e (rows s p xs) (message s p xs len)

theorem accounts (h : Runtime s p xs len e keys) (wide : 16 ≤ len) (count : xs.length = 14)
    (tag : (message s p xs len).take 8 = ActivateRoute.tag) (shape : Body xs (receiver s p xs len)) :
    Accounts s p xs len e keys := by
  have orig := BankActiveBody.original count shape
  have valid (i n : Nat) (idx : i < xs.length) (f : Field xs i n (receiver s p xs len)) :
      Data xs i n := ⟨idx,f.width,h.passive i idx f.original f.owner⟩
  exact ⟨⟨⟨h.serialized.wire,h.serialized.low,orig⟩,wide,h.canonical,count,tag,
    valid 4 51 (by omega) shape.admin.markets.state,valid 5 243 (by omega) shape.admin.risk,
    h.room,h.aligned,h.slot,h.now⟩,h.id,valid 1 42 (by omega) shape.admin.parents.config,
    valid 2 82 (by omega) shape.admin.parents.domain,valid 3 83 (by omega) shape.admin.markets.market,
    valid 6 92 (by omega) shape.reserves.insurance,valid 7 69 (by omega) shape.reserves.fees,
    valid 8 76 (by omega) shape.reserves.budget,valid 9 64 (by omega) shape.reserves.layout,
    fun i low hi => valid i 59 (by omega) (shape.counters i low hi)⟩

variable (h : Runtime s p xs len e keys)
include h

theorem decision : GovernProof.Success (Activate.entry p s) ↔ Rule s p xs len e keys := by
  constructor
  · rintro ⟨t,ok⟩
    obtain ⟨_,wide,_⟩ := form h.serialized.wire ok
    obtain ⟨count,tag,shape⟩ := required h.serialized h.room ok
    have bank := accounts h wide count tag shape
    exact ⟨wide,count,tag,(BankAlias.distinct h.canonical).mp bank.bank.table.original,
      (BankActiveBank.decision bank (h.service wide count tag shape)).mp ⟨t,ok⟩⟩
  · rintro ⟨wide,count,tag,distinct,rule⟩
    have orig := (BankAlias.distinct h.canonical).mpr distinct
    have shape := BankActiveBody.body h.id orig count rule
    exact (BankActiveBank.decision (accounts h wide count tag shape) (h.service wide count tag shape)).mpr rule

theorem committed (ok : Activate.entry p s = .ok () t) :
    Rule s p xs len e keys ∧ BankRetain.Preserved s t p xs len writes ∧ traceOf t = traceOf s ∧
      ActivateInput.Host e (message s p xs len) (rows s p xs) (row t p xs 4) (row t p xs 5) := by
  have rule := (decision h).mp ⟨_,ok⟩
  obtain ⟨_,wide,_⟩ := form h.serialized.wire ok
  obtain ⟨count,tag,shape⟩ := required h.serialized h.room ok
  exact ⟨rule,BankActiveBank.committed (accounts h wide count tag shape) (h.service wide count tag shape) ok⟩

theorem rollback (no : ¬Rule s p xs len e keys) :
    ∃ code post, Activate.entry p s = .err code post ∧ OwnerReceipt.visible s (Activate.entry p s) = s :=
  BankShape.rollback (fun yes => no ((decision h).mp yes))

end Program.BankActiveComplete
