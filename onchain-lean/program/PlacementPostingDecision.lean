import PlacementPostingStore

namespace Program.PlacementPostingDecision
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

open PlacementPostingRoute (assess route settle)
open PlacementWireReceipt (expected)
open PlaceBinding (generation)
variable {msg : Bytes} {book : PlacementBank.Rows}

open PlacementPostingPrice (fee charge Price Amounts)
open PlacementPostingRoute (write)

open PlacementSlotResult (store)
open PlacementPostingSettle (commit)
variable {cost : Ptr}

open PlacementPostingSlot (saved)

open PlacementPostingStore (priced finish)

def Reserved (s y w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (ip : Raw) (i ctx prior : Ptr) :=
  let msg := BankWire.message s p xs len
  word ip 149 = 0 ∧ rev msg ≠ 0xffffffffffffffff ∧
    ∃ cost total, Price msg (rows s p xs).risk ip prior cost total ∧
      Amounts msg ip prior cost total ∧
      finish s p len xs i ctx cost total (saved y (position p xs i) msg ip total) = .ok () w

def response (s v y : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (ip : Raw) (i ctx prior : Ptr) :=
  if word ip 149 = 0 then priced s y p len xs ip i ctx
    (charge (BankWire.message s p xs len) (rows s p xs).risk ip prior)
  else .err 6099 v

theorem accepted {a : Ptr} (input : BytesAt v a (BankWire.message s p xs len))
    (size : 152 ≤ (BankWire.message s p xs len).length) :
    response s v y p len xs ip i ctx prior = .ok () w ↔
      Reserved s y w p len xs ip i ctx prior := by
  unfold response Reserved
  constructor
  · intro run
    split at run
    · next zero =>
      cases q : charge (BankWire.message s p xs len) (rows s p xs).risk ip prior with
      | none => rw [q,priced] at run;cases run
      | some pair =>
        obtain ⟨risk,next⟩ := pair
        obtain ⟨c,n,rfl,rfl,price,amounts⟩ := PlacementPostingPrice.funded input size q
        rw [q,priced] at run
        simp only [Int.toNat_natCast,UInt64.ofNat_toNat] at run
        split at run
        · cases run
        · next live => exact ⟨zero,live,c,n,price,amounts,run⟩
    · cases run
  · rintro ⟨zero,live,c,n,price,_,op⟩
    have eq : charge (BankWire.message s p xs len) (rows s p xs).risk ip prior =
        some ((c.toNat : Int),(n.toNat : Int)) := PlacementCharge.exactQuote.mpr price
    rw [ite_eq_left zero,eq,priced,ite_eq_right live]
    simp only [Int.toNat_natCast,UInt64.ofNat_toNat,op]

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (facts : Inputs s t z u p len xs e mask i k b)
    (space : 2080 ≤ s.stackSp.toNat)
    (ok : Valid e (BankWire.message s p xs len) (rows s p xs) ip prior)
    (op : prepare p len xs i (base z) u = .ok () v)
    (receipt : Prepared s u v p len xs e ip i mask (base z))
include h ready tail chosen facts space ok op receipt

theorem result :
    ∃ y m n, m ≤ 1888 ∧ 96 ≤ n ∧ n ≤ 192 ∧ Frame s v m ∧ Frame v y n ∧
      assess p len xs i (word ip 45) prior v = PlacementWireReceipt.finish y
        (charge (BankWire.message s p xs len) (rows s p xs).risk ip prior) ∧
      post s p len xs mask i (base z) prior v = response s v y p len xs ip i (base z) prior ∧
      ∀ w, post s p len xs mask i (base z) prior v = .ok () w ↔
        Reserved s y w p len xs ip i (base z) prior := by
  obtain ⟨m,small,first⟩ :=
    PlacementPostingFrame.preserved h ready tail chosen facts (by omega) op receipt
  have lev := first.level
  obtain ⟨y,n,lo,hi,fr,check,route⟩ :=
    PlacementPostingStore.paid h ready tail chosen first ok (base z) (by omega)
  have same : post s p len xs mask i (base z) prior v =
      response s v y p len xs ip i (base z) prior := by
    rw [PlacementPostingRoute.parts h ready tail chosen first,route,response]
  refine ⟨y,m,n,small,lo,hi,first,fr,check,same,?_⟩
  intro w
  rw [same]
  exact accepted (PlacementRequestImage.reads h ready tail chosen first).1 (PlaceShape.fits ok.1)

end Program.PlacementPostingDecision
