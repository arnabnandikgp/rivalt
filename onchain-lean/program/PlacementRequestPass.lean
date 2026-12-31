import PlacementRequestTerms

namespace Program.PlacementRequestPass
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail)
open PlacementChosen (cursor Chosen)
open PlacementBranchStart (buffer)
open PlacementContextData (Inputs)
open MakerClock (ptr stamp)
variable {s t u v z : SvmState} {p len height mask i : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {rt : StartRule.Runtime} {keys : Nat → Key} {k : Key} {b : UInt8}
    {ip : Raw} {used : Nat}

open PlacementPositionRoute (request)
open PlacementBankTail (count)
open PlacementBranchStart (endArgs)
open PlacementContext (base state)
open CollectSequence (bind)
variable {ctx slot now prior : Ptr}

open PlacementRequestRoute (Retains prepare post)
open PlacementRequestTerms (Valid)
open PlacementPositionRoute (page)
open PlacementContextGate (AtRequest)
open PlacementContextPass (Routed)
open PlacementPackedCheck (Allowed step)
open PlacementBankTail (rest)
open PlacementPositionRule (Named address)
variable {w : SvmState}

def Posting (s u v : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (mask i : Ptr) (ip : Raw) (z : SvmState) :=
  ∃ prior w, Valid e (BankWire.message s p xs len) (rows s p xs) ip prior ∧
    prepare p len xs i (base z) u = .ok () w ∧ post s p len xs mask i (base z) prior w = .ok () v

def Checked (s t v : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (mask i : Ptr) (ip : Raw) (w : SvmState) :=
  ∃ k b, e.derive (PackedRule.pageSeeds (rows s p xs).ma ip (byte (rows s p xs).order 106)) =
      some (k,b) ∧
    ∀ z, page p len xs (buffer (stamp t)) i w = .ok b z →
      Inputs s t z (state z p len xs mask i) p len xs e mask i k b ∧
      Posting s (state z p len xs mask i) v p len xs e mask i ip z

def Stable (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) :=
  ∀ i ip, Chosen s p xs e i ip → ∀ z mask k b,
    Inputs s t z (state z p len xs mask i) p len xs e mask i k b →
    Retains s (state z p len xs mask i) p len xs i (base z)

def Passed (s t u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) :=
  ∃ mask, Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask ∧
    ∀ v, step s (stamp t) p xs len = .ok mask v →
      ∃ i ip, Chosen s p xs e i ip ∧ Named e (rows s p xs).ma ip ∧
        ∀ w, address p len xs i v = .ok () w → Checked s t u p len xs e mask i ip w

variable (h : PlacementRawEntry.Runtime s p xs len e) (ready : Ready s p xs len height e true)
    (tail : Tail xs keys) (stable : Stable s t p len xs e) (service : rt.find = e.derive)
include h ready tail stable service

theorem pass (chosen : Chosen s p xs e i ip) :
    AtRequest s t v p len xs e mask i ip w ↔ Checked s t v p len xs e mask i ip w := by
  unfold AtRequest Checked
  apply exists_congr
  intro k
  apply exists_congr
  intro b
  apply and_congr_right
  intro derived
  apply forall_congr'
  intro z
  apply forall_congr'
  intro _
  apply and_congr_right
  intro input
  rw [PlacementRequestRoute.accepted h ready tail chosen input service derived
    (stable i ip chosen z mask k b input)]
  simp only [Posting,PlacementRequestTerms.clock input service]

theorem accepted (room : 1504 ≤ s.stackSp.toNat) (rd : PlacementBankClock.Read s t e)
    (svc : PlacementContextGate.Services s t p len xs e) :
    PlacementBankOrder.branch p len xs true (ptr t) (stamp t) = .ok () u ↔
      Passed s t u p len xs e := by
  rw [PlacementContextPass.accepted h ready tail room rd svc]
  unfold Routed Passed
  apply exists_congr
  intro mask
  apply and_congr_right
  intro _
  apply forall_congr'
  intro v
  apply forall_congr'
  intro _
  apply exists_congr
  intro i
  apply exists_congr
  intro ip
  apply and_congr_right
  intro chosen
  simp only [pass h ready tail stable service chosen]

end Program.PlacementRequestPass
