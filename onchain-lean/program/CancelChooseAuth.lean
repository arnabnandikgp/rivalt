import CancelChooseSlot
import CancelPackedLookupPolicy
import CancelLookupLoaded

namespace Program.CancelChooseAuth
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (rows)
open MakerClock (stamp)
open CancelEntryReached (Reached)
variable {s t u : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env}
variable {packed : Bool}
open CancelClockLookup (depth)
open CancelClockLookup (number)
open CancelClockLookup (order addr)
open IndividualRead (terms)
open PackedBytes (atOffset)
open CancelWitnessTail (Clean)
open BankReleaseTail (Fresh)
variable {rt : StartRule.Runtime} {b : Bool}

def Answers (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (rt : StartRule.Runtime) (packed : Bool) :=
  if packed then CancelPackedLookupPolicy.Agrees s t p xs len e rt
  else CancelLookupLoaded.Agrees s t p xs len e rt

def Authentic (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (rt : StartRule.Runtime) (packed : Bool) :=
  if packed then CancelPackedLookupPolicy.Accepted e rt (rows s p xs)
    (CancelPackedLookupInput.signed s p len xs)
  else CancelLookupLoaded.Accepted e rt (rows s p xs)

theorem lookup (a : Answers s t p len xs e rt packed) :
    CancelClockLookup.Ready s t p len xs e packed ↔ Authentic s p len xs e rt packed := by
  cases packed
  · exact CancelLookupLoaded.policy a
  · exact CancelPackedLookupPolicy.policy a

def Gate (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (packed : Bool) :=
  CancelDispatchResult.Ready s p xs len height e packed ∧ Clean xs ∧ Fresh xs ∧
    Authentic s p len xs e rt packed

def Service (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) :=
  ∀ b t, CancelDispatch.run p height s = .ok b t → Clean xs → Fresh xs →
    Answers s t p len xs e rt b

variable (h : CancelGateRaw.Runtime s p xs len e) (clock : PlacementBankClock.Runtime s e)
    (svc : Service s p len height xs e rt)
include h clock svc

theorem handoff :
    (∃ t u tail, Reached s t u p len height tail xs e packed) ↔
    Gate s p len height xs e rt packed := by
  constructor
  · rintro ⟨t,u,tail,got⟩
    exact ⟨got.fixed.bank.gate,got.clean,got.fresh,
      (lookup (svc _ _ got.gate got.clean got.fresh)).mp got.fixed.lookup.ready⟩
  · rintro ⟨ok,clean,fresh,auth⟩
    obtain ⟨t,pre⟩ := (CancelDispatchResult.checked h height packed).iff.mpr ok
    have yes := (lookup (svc _ _ pre clean fresh)).mpr auth
    let id := number s p len xs packed
    let endAt := atOffset (addr p xs packed id) (terms (order s p xs packed id))
    obtain ⟨u,op⟩ := (CancelClockLookup.checked (tail:=endAt) h pre clock).mpr ⟨yes,rfl⟩
    exact ⟨t,u,endAt,clean,fresh,pre,op,CancelClockResult.read h pre clock op⟩

omit h clock svc in
theorem packedMode (gate : Gate s p len height xs e rt true) :
    byte (rows s p xs).ma 78 = 0 := gate.1.2.2.2.2.2 rfl

omit h clock svc in
theorem space (got : Reached s t u p len height tail xs e packed)
    (room : 2408 ≤ s.stackSp.toNat) : 1784 ≤ (stamp u).stackSp.toNat := by
  have level := got.fixed.bank.frame.level
  unfold CancelClockLookup.depth at level
  split at level <;> omega

end Program.CancelChooseAuth
