import LaneEndAliasTail

namespace Program.LaneEndFixed
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts MakerDynamic GovernInput GovernCheck
variable {o b a m l q p pid len : Ptr} {owner budget reg : Raw}
    {e : FirmRule.Env} {xs : List SerializedAccSpec} {keys : Nat → Key} {id : Key}
open LaneEndAddresses
open MakerExitLookup (regKey regResult marginResult)
open MakerExitHeader (checkReg)
open MakerExitRequest (registrationSeeds marginSeeds)
open FirmWriteRule (laneSeeds)
open LaneEndAuthority (BudgetOK RegOK LaneOK PosOK Rights env)
open BankTable (record descriptor)
variable {i used : Nat}
open LaneEndFront ( rights prepare)
open LaneEndCompare (allowed)
open LaneEndResponse (witnesses forecast)
open BankTable (records)
open LaneEndOutcome (Receipt)
variable {find : List Bytes → Option Key} {ix : Bytes} {n : Ptr} {k : Bool} {z : LaneEndWitness.Extra} {op : SolanaM Unit}
open LaneEndBankRows (Prefix ptr)
open LaneEndPostSetup (execute)
open LaneEndRoute (remaining call)
variable {code : Ptr} {v w : SvmState}
    (input : BankObserved.Input s p xs len) (canonical : BankAlias.Canonical xs keys)
    (many : 6 ≤ xs.length)

theorem front (ok : LaneEndFront.first o m l q s = .ok () t) :
    s.mem m = ABI.nonDupMarker ∧ s.mem l = ABI.nonDupMarker ∧ s.mem q = ABI.nonDupMarker ∧ t = s := by
  simp only [LaneEndFront.first,Owner.check,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireNonDup_ok_iff,AccountView.dataLen,rawLoadU64,SvmStep.ok.injEq,require_ok_iff] at ok
  grind

theorem header (ok : MakerExit.header b pid 76 0x462906f4ce9d4e28 s = .ok () t) :
    s.mem b = ABI.nonDupMarker ∧ t = s := by
  simp only [MakerExit.header,Owner.check,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireWritable_ok_iff,requireKeyEq_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,
    SvmStep.ok.injEq,require_ok_iff] at ok
  grind

theorem version (ok : LaneEndLinks.checkBudget b s = .ok () t) : t = s := by
  simp only [LaneEndLinks.checkBudget,bind_ok_iff,loadU8,rawLoadU8,
    SvmStep.ok.injEq,require_ok_iff] at ok
  grind

include input many in
theorem budgetFrame (room : 112 ≤ s.stackSp.toNat)
    (ok : LaneEndAccess.budget (accPtr p xs 1) (accPtr p xs 4) pid s = .ok () t) :
    (descriptor xs 1).isDup = false ∧ Frame s t 112 := by
  rw [LaneEndLinks.budgetParts] at ok
  obtain ⟨⟨⟩,u,first,rest⟩ := (bind_ok_iff ..).mp ok
  obtain ⟨marker,rfl⟩ := header first
  have hi : 1 < xs.length := by omega
  have orig := BankDescriptor.original input hi (BankObserved.initial _) marker
  have view := (BankSlot.setup input.wire input.low (BankTable.member hi) orig).1
  obtain ⟨⟨⟩,v,key,last⟩ := (bind_ok_iff ..).mp rest
  have fr := (budgetLookup (l:=accPtr p xs 4) (pid:=pid) view.info.address room).frame v key
  exact ⟨orig,version last ▸ fr⟩

include input many canonical in
theorem original (room : 112 ≤ s.stackSp.toNat) (ok : prepare p pid xs s = .ok () t) :
    LaneEndUnique.Fixed xs := by
  rw [prepare,LaneEndPrepare.parts] at ok
  obtain ⟨⟨⟩,u,first,rest⟩ := (bind_ok_iff ..).mp ok
  obtain ⟨ma,ln,ps,rfl⟩ := front first
  obtain ⟨⟨⟩,v,budget,more⟩ := (bind_ok_iff ..).mp rest
  obtain ⟨orig,fr⟩ := budgetFrame input many room budget
  rw [LaneEndPrepare.ownerSteps] at more
  obtain ⟨⟨⟩,w,reg,_⟩ := (bind_ok_iff ..).mp more
  rw [LaneEndLinks.regParts] at reg
  obtain ⟨⟨⟩,_,head,_⟩ := (bind_ok_iff ..).mp reg
  have registration := (FirmPermitHeader.marker head).1
  intro i hi
  have member : i < xs.length := by omega
  match i with
  | 0 =>
    cases d : (descriptor xs 0).isDup
    · rfl
    obtain ⟨j,lt,_⟩ := (canonical.repeated _ member).mp d
    omega
  | 1 => exact orig
  | 2 => exact BankDescriptor.original input member fr registration
  | 3 => exact BankDescriptor.original input member (BankObserved.initial _) ma
  | 4 => exact BankDescriptor.original input member (BankObserved.initial _) ln
  | 5 => exact BankDescriptor.original input member (BankObserved.initial _) ps
  | i+6 => omega

end Program.LaneEndFixed
