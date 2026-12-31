import PlacementPostingSettle
import PlacementFundedSlot

namespace Program.PlacementPostingSlot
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

def opening (msg : Bytes) := rev msg == 0

def number (msg : Bytes) (ip : Raw) : Nat :=
  Wire.read ip.data 145 4 + RestingSlot.bit (opening msg)

def saved (v : SvmState) (a : Ptr) (msg : Bytes) (ip : Raw) (total : Ptr) :=
  store v (a+53) total (UInt64.ofNat (number msg ip))

variable {a : Ptr}

theorem words (data : BytesAt v a ip.data) (size : ip.data.length = 157) :
    v.readU64 (a+53+84) = word ip 137 ∧
    (v.readU32 (a+53+92)).toNat = Wire.read ip.data 145 4 := by
  rw [UInt64.add_assoc,UInt64.add_assoc a 53 92,
    show (53:Ptr)+84=137 by decide,show (53:Ptr)+92=145 by decide]
  exact ⟨OwnerRead.wordAt data 137 (by omega),read32 data 145 (by omega)⟩

variable (data : BytesAt v a ip.data) (size : ip.data.length = 157)
    (ok : Valid e msg book ip prior) (funds : Amounts msg ip prior cost total)
include data size ok

theorem room : number msg ip < 2^32 := by
  have current := (words data size).2
  have lim := (v.readU32 (a+53+92)).toNat_lt
  have fresh := (PlacementRequestTerms.reservation ok).1
  simp only [number,RestingSlot.bit,opening,beq_iff_eq]
  split
  · next h => have := fresh h;omega
  · omega

include funds

theorem save :
    PlacementSlot.change (a+53) (word ip 137-prior) (total-prior) total true (opening msg) v =
      .ok () (saved v a msg ip total) := by
  obtain ⟨held,used⟩ := words data size
  have old := UInt64.le_iff_toNat_le.mp (PlacementPostingPrice.previous ok)
  have larger := UInt64.lt_iff_toNat_lt.mp funds.grows
  have limit := room data size ok
  have count : (UInt64.ofNat (number msg ip)).toNat = number msg ip := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  apply PlacementSlotResult.result.mpr
  refine ⟨total,UInt64.ofNat (number msg ip),?_,rfl⟩
  simp only [PlacementSlotResult.Success,used,held,count,PlacementFundedSlot.diff old,
    PlacementFundedSlot.diff (show prior.toNat ≤ total.toNat by omega)]
  refine ⟨fun _ isNew => ?_,by omega,by omega,rfl,limit,fun _ => trivial⟩
  exact ((PlacementRequestTerms.reservation ok).1 (beq_iff_eq.mp isNew)).1

theorem receipt (bound : (a+53).toNat+96 ≤ 2^64) :
    let t := saved v a msg ip total
    t.readU64 (a+53+84) = total ∧ (t.readU32 (a+53+92)).toNat = number msg ip ∧
    traceOf t = traceOf v ∧
    ∀ j : Ptr, j.toNat < a.toNat+137 ∨ a.toNat+149 ≤ j.toNat → t.mem j = v.mem j := by
  have fit := data.fits
  have eq : (a+53).toNat = a.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  obtain ⟨_,n,same,trace,out⟩ := PlacementSlotResult.stored bound (save data size ok funds)
  rw [(words data size).2] at n
  exact ⟨same rfl,n,trace,fun j skip => out j (by omega)⟩

end Program.PlacementPostingSlot
