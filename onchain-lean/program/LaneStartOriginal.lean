import LaneStartOutcome
import ProducerOriginal

namespace Program.LaneStartOriginal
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
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open LaneStartScope (Scope Away later together)
open MakerDynamic (data name)
open LaneStartWire (Find)
variable (wire : BankObserved.Input s p xs len) (many : 14 ≤ xs.length)

def Early (xs : List SerializedAccSpec) :=
  ∀ i, i < 9 ∨ i = 13 → (descriptor xs i).isDup = false

theorem header {q pid size disc : Ptr}
    (ok : FirmPublish.header q pid size disc s = .ok () t) :
    s.mem q = ABI.nonDupMarker ∧ t = s := by
  have same := ProducerOriginal.header ok
  rw [FirmPublish.header,bind_ok_iff] at ok
  obtain ⟨_,_,head,_⟩ := ok
  exact ⟨((requireNonDup_ok_iff ..).mp head).1,same⟩

theorem writable {q pid size disc : Ptr}
    (ok : MakerExit.header q pid size disc s = .ok () t) :
    s.mem q = ABI.nonDupMarker ∧ t = s ∧ s.readU64 (q+ABI.accDataLenOffset) = size := by
  simp only [MakerExit.header,Owner.check,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,requireWritable_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,
    SvmStep.ok.injEq,require_ok_iff,beq_iff_eq] at ok
  grind

include wire many

theorem early (ok : gate p len xs s = .ok () t) :
    Early xs ∧ t = s ∧ s.readU64 (budget p xs+ABI.accDataLenOffset) = 76 := by
  simp only [gate,LaneStart.headers,GovernRole.assoc,bind_ok_iff,OwnerContext.one,
    requireSigner_ok_iff,requireWritable_ok_iff,requireNonDup_ok_iff] at ok
  obtain ⟨_,⟨g,rfl⟩,_,⟨o,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,c,_,r,_,m,_,k,_,b,
    _,⟨ip,rfl⟩,_,⟨l,rfl⟩,y,rfl⟩ := ok
  obtain ⟨c,rfl⟩ := header c
  obtain ⟨r,rfl⟩ := header r
  obtain ⟨m,rfl,_⟩ := writable m
  obtain ⟨k,rfl⟩ := header k
  obtain ⟨b,rfl,size⟩ := writable b
  refine ⟨?_,rfl,size⟩
  intro i hi
  apply BankDescriptor.original wire (by omega) (BankObserved.initial _)
  have choices : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 ∨ i = 13 := by omega
  rcases choices with h|h|h|h|h|h|h|h|h|h <;> subst i
  · exact g
  · exact o
  · exact c
  · exact r
  · exact m
  · exact k
  · exact b
  · exact ip
  · exact l
  · exact y

variable (fixed : Early xs) (fr : Scope s u p xs)
include fixed fr

theorem marker (hi : 9 ≤ i) (lt : i < xs.length) :
    u.mem (accPtr p xs i) = s.mem (accPtr p xs i) := by
  have who := BankFundSpace.slot wire (i := 1) (by omega) (fixed _ (by decide))
  have m := BankFundSpace.slot wire (i := 7) (by omega) (fixed _ (by decide))
  have r := BankFundSpace.slot wire (i := 8) (by omega) (fixed _ (by decide))
  have a := BankRegWindow.order wire (i := 1+1) (j := i) (by omega) (by omega)
  have b := BankRegWindow.order wire (i := 7+1) (j := i) (by omega) (by omega)
  have c := BankRegWindow.order wire (i := 8+1) (j := i) hi (by omega)
  have low := wire.low
  have base := who.low
  have fund := who.funds
  have left := m.owner
  have right := r.owner
  have one := who.pad
  have two := m.pad
  have three := r.pad
  apply fr.keep _ (by omega)
  unfold Away Outside inSpanNat payer position lane
  rw [show (157:Ptr).toNat = 157 by rfl,show (191:Ptr).toNat = 191 by rfl]
  exact ⟨⟨by omega,by omega⟩,⟨by omega,by omega⟩⟩

theorem address (lo : 2 ≤ i) (lt : i ≤ 6) :
    Address.Stored u (AccountView.keyPtr (accPtr p xs i)) (row s p xs i).account.key := by
  have who := BankFundSpace.slot wire (i := 1) (by omega) (fixed _ (by decide))
  have thisSlot := BankFundSpace.slot wire (i := i) (by omega) (fixed _ (by omega))
  have m := BankFundSpace.slot wire (i := 7) (by omega) (fixed _ (by decide))
  have r := BankFundSpace.slot wire (i := 8) (by omega) (fixed _ (by decide))
  have addr := (BankSlot.setup wire.wire wire.low (BankTable.member (i := i) (by omega))
    (fixed _ (by omega))).1.info.address
  have a := BankRegWindow.order wire (i := 1+1) (j := i) lo (by omega)
  have b := BankRegWindow.order wire (i := i+1) (j := 7) (by omega) (by omega)
  have c := BankRegWindow.order wire (i := i+1) (j := 8) (by omega) (by omega)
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
  unfold Away Outside inSpanNat payer position lane
  exact ⟨⟨by omega,by omega⟩,⟨by omega,by omega⟩⟩

end Program.LaneStartOriginal
