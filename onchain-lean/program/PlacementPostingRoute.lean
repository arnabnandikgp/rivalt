import PlacementPostingWire

namespace Program.PlacementPostingRoute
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

open PlacementBankTail (rest)
open PlacementTickPass (position tick)
open LaneCashLeg (inspect spent)
open PlacementContextView (Known)
open PlacementRequestPass (Stable)
variable {w : SvmState}

open PlacementSiteGate (Prepared)
open PlacementRequestRoute (prepare post)
open PlacementRequestTerms (Valid)
open PlacementMemberDecision (kind)

open PlacementPackedTrailer (rev ident)
open CollectSequence (refused)
variable {y : SvmState} {total aggregate : Ptr}

def write (p len : Ptr) (xs : List SerializedAccSpec) (i ctx prior aggregate total revision id gen fee : Ptr)
    (bump : UInt8) : SolanaM Unit := do
  let x := slots p xs len
  let held := total-prior
  let slot := position p xs i+53
  PlacementSlot.change slot (aggregate-prior) held total true (revision == 0)
  PlacementDeparture.finish ctx (dataPtr x.ma) (dataPtr x.exec) slot
  PlacementOutput.write (dataPtr x.order) (OwnerPair.message p xs) (keyPtr x.ma) (dataPtr x.exec)
    (keyPtr x.actor) id gen (revision+1) (held-fee) total bump true

def settle (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (i ctx prior aggregate total : Ptr) : SolanaM Unit := do
  let x := slots p xs len
  let ix := OwnerPair.message p xs
  let revision ← loadU64 (endArgs s p xs len) 0
  let id ← loadU64 (endArgs s p xs len) 8
  let gen ← loadU64 ix 108
  let bump ← loadU8 (dataPtr x.order) 9
  SolanaM.require (revision != 0xffffffffffffffff) 6025
  SolanaM.require (prior <= aggregate) 6013
  let fee ← loadU64 ix 84
  write p len xs i ctx prior aggregate total revision id gen fee bump

def assess (p len : Ptr) (xs : List SerializedAccSpec) (i cash prior : Ptr) :=
  PlacementFlat.wire (position p xs i+53) (OwnerPair.message p xs)
    (dataPtr (slots p xs len).risk) cash prior

def route (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i ctx prior : Ptr)
    (ip : Raw) : SolanaM Unit :=
  assess p len xs i (word ip 45) prior >>= settle s p len xs i ctx prior (word ip 137)

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (fr : Frame s v used)
include h ready tail chosen fr

theorem parts (mask ctx prior : Ptr) :
    post s p len xs mask i ctx prior v =
      if word ip 149 = 0 then route s p len xs i ctx prior ip v else .err 6099 v := by
  have im := (PlacementChosen.located h ready tail fr chosen).2.bytes
  have size : ip.data.length = 157 := chosen.2.2.2.2.2.1
  have read (j : Nat) (hj : j+8 ≤ ip.data.length) :
      loadU64 (position p xs i) (UInt64.ofNat j) v = .ok (word ip j) v := by
    rw [RouteRule.wordLoad,position,OwnerRead.wordAt im j hj]
  obtain ⟨lo,hi⟩ := PlacementPostingWire.bounds h ready tail chosen
  have slot := inputAddr_ok (room:=96) lo hi v
  have dust : loadU64 (position p xs i) 149 v = .ok (word ip 149) v := read 149 (by omega)
  have cash : loadU64 (position p xs i) 45 v = .ok (word ip 45) v := read 45 (by omega)
  have total : loadU64 (position p xs i) 137 v = .ok (word ip 137) v := read 137 (by omega)
  simp only [post,PlacementFlat.post,ite_true,CreateInvoke.pureBind,
    position] at slot dust cash total ⊢
  rw [bind slot,bind dust]
  by_cases zero : word ip 149 = 0
  · rw [ite_eq_left zero,bind (show SolanaM.require (word ip 149 == 0) 6099 v = .ok () v by
      rw [zero];rfl),bind cash,bind total]
    rfl
  · rw [ite_eq_right zero,refused (show SolanaM.require (word ip 149 == 0) 6099 v = .err 6099 v by
      simp [SolanaM.require,zero,SolanaM.fail])]

end Program.PlacementPostingRoute
