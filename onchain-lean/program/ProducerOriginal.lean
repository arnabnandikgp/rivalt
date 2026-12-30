import ProducerComplete
import ProducerAliases

namespace Program.ProducerOriginal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open ProducerRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open ProducerPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}
open ProducerFront (Prepared)
open ProducerServices (Services balance)
open ProducerScope (Scope Away retained together later)
variable (wire : BankObserved.Input s p xs len) (many : 9 ≤ xs.length)

def Early (xs : List SerializedAccSpec) :=
  ∀ i, i < 6 ∨ i = 8 → (descriptor xs i).isDup = false

theorem header {q pid size disc : Ptr}
    (ok : FirmPublish.header q pid size disc s = .ok () t) : t = s := by
  simp only [FirmPublish.header,Owner.check,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,SvmStep.ok.injEq,require_ok_iff] at ok
  grind

include wire many

theorem early (ok : gate p len xs s = .ok () t) : Early xs ∧ t = s := by
  simp only [gate,ProducerEnroll.originals,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,requireNonDup_ok_iff] at ok
  obtain ⟨_,first,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,cf,dm⟩ := ok
  obtain ⟨_,⟨g,rfl⟩,_,⟨o,rfl⟩,_,⟨m,rfl⟩,_,⟨r,rfl⟩,_,⟨c,rfl⟩,_,⟨d,rfl⟩,y,rfl⟩ := first
  have f := header cf
  subst_vars
  refine ⟨?_,header dm⟩
  intro i hi
  apply BankDescriptor.original wire (by omega) (BankObserved.initial _)
  have choices : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 8 := by omega
  rcases choices with h|h|h|h|h|h|h <;> subst i
  · exact g
  · exact o
  · exact c
  · exact d
  · exact m
  · exact r
  · exact y

variable (fixed : Early xs) (fr : Scope s u p xs)
include fixed fr

theorem marker (hi : 6 ≤ i) (lt : i < xs.length) :
    u.mem (accPtr p xs i) = s.mem (accPtr p xs i) := by
  have who := BankFundSpace.slot wire (i := 1) (by omega) (fixed _ (by decide))
  have m := BankFundSpace.slot wire (i := 4) (by omega) (fixed _ (by decide))
  have r := BankFundSpace.slot wire (i := 5) (by omega) (fixed _ (by decide))
  have a := BankRegWindow.order wire (i := 1+1) (j := i) (by omega) (by omega)
  have b := BankRegWindow.order wire (i := 4+1) (j := i) (by omega) (by omega)
  have c := BankRegWindow.order wire (i := 5+1) (j := i) hi (by omega)
  have low := wire.low
  have base := who.low
  have fund := who.funds
  have left := m.owner
  have right := r.owner
  have one := who.pad
  have two := m.pad
  have three := r.pad
  apply fr.keep _ (by omega)
  unfold Away Outside inSpanNat payer margin reg
  rw [show (1698:Ptr).toNat = 1698 by rfl,show (215:Ptr).toNat = 215 by rfl]
  exact ⟨⟨by omega,by omega⟩,⟨by omega,by omega⟩⟩

theorem address (lo : 2 ≤ i) (lt : i ≤ 3) :
    Address.Stored u (AccountView.keyPtr (accPtr p xs i)) (row s p xs i).account.key := by
  have who := BankFundSpace.slot wire (i := 1) (by omega) (fixed _ (by decide))
  have thisSlot := BankFundSpace.slot wire (i := i) (by omega) (fixed _ (by omega))
  have m := BankFundSpace.slot wire (i := 4) (by omega) (fixed _ (by decide))
  have r := BankFundSpace.slot wire (i := 5) (by omega) (fixed _ (by decide))
  have addr := (BankSlot.setup wire.wire wire.low (BankTable.member (i := i) (by omega))
    (fixed _ (by omega))).1.info.address
  have a := BankRegWindow.order wire (i := 1+1) (j := i) lo (by omega)
  have b := BankRegWindow.order wire (i := i+1) (j := 4) (by omega) (by omega)
  have c := BankRegWindow.order wire (i := i+1) (j := 5) (by omega) (by omega)
  have off := thisSlot.key
  have fund := who.funds
  have left := m.owner
  have right := r.owner
  have one := who.pad
  have two := thisSlot.pad
  refine ⟨Nat.le_trans fr.stack addr.above,BankFundMeta.keep addr.bytes ?_⟩
  rw [width]
  intro j first last
  apply fr.keep j (Nat.le_trans addr.above first)
  unfold Away Outside inSpanNat payer margin reg
  exact ⟨⟨by omega,by omega⟩,⟨by omega,by omega⟩⟩

theorem auth (room : 208 < u.stackSp.toNat)
    (hit : ProducerLate.auth p len xs u = .ok () v) : Frame u v 160 := by
  have cfgKey := address wire many fixed fr (i := 2) (by decide) (by decide)
  have domKey := address wire many fixed fr (i := 3) (by decide) (by decide)
  simp only [ProducerLate.auth,FirmEnrollProtocol.parts,ProducerDomain.parts,
    bind_ok_iff,OwnerContext.one] at hit
  obtain ⟨x,⟨t,one,gate⟩,y,two,tail⟩ := hit
  have same : x = t := by
    simp only [FirmEnrollProtocol.check,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
      loadU8,rawLoadU8,SvmStep.ok.injEq,require_ok_iff] at gate
    grind
  subst x
  have first := (FirmEnrollProtocol.derived (pid := program p xs len) cfgKey (by omega)).frame _ one
  have second := (ProducerDomain.derived (pid := program p xs len) (keyAfter domKey first)
    (by have := first.level;omega)).frame _ two
  have same : v = y := by
    simp only [ProducerDomain.version,bind_ok_iff,loadU8,rawLoadU8,SvmStep.ok.injEq,require_ok_iff] at tail
    grind
  subst v
  exact GovernInput.compose first second

theorem unique (room : 208 < u.stackSp.toNat)
    (ok : late p len xs u = .ok () v) : BankOriginal.Unique xs := by
  rw [ProducerLate.parts] at ok
  obtain ⟨⟨⟩,q,hit,step⟩ := (bind_ok_iff ..).mp ok
  have frame := auth wire many fixed fr room hit
  obtain ⟨⟨⟩,_,test,_⟩ := (bind_ok_iff ..).mp step
  simp only [ProducerApproval.gateApproval,bind_ok_iff,OwnerContext.one,require_ok_iff,requireNonDup_ok_iff] at test
  obtain ⟨_,⟨_,rfl⟩,_,⟨count,rfl⟩,_,⟨pm,rfl⟩,cm,_⟩ := test
  rw [beq_iff_eq,← UInt64.toNat_inj,MakerRoute.countEq wire.wire] at count
  have nine : xs.length = 9 := count
  have latest := later fr frame
  intro i hi
  by_cases early : i < 6 ∨ i = 8
  · exact fixed i early
  have mark := marker wire many fixed latest (i := i) (by omega) hi
  apply BankShape.original (BankDescriptor.valid wire hi)
  rw [← mark]
  rcases (by omega : i = 6 ∨ i = 7) with e|e
  · subst i;exact pm
  · subst i;exact cm

end Program.ProducerOriginal
