import PlacementPostingRoute

namespace Program.PlacementPostingPrice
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

def fee (msg : Bytes) := PlaceTerms.word msg 84

def charge (msg : Bytes) (risk ip : Raw) (prior : Ptr) :=
  expected msg (ip.data.drop 53) risk (word ip 45) prior

def Price (msg : Bytes) (risk ip : Raw) (prior cost total : Ptr) :=
  PlacementCharge.Accepted msg (word ip 45).toNat prior.toNat [] []
    (PlacementWireImage.row (ip.data.drop 53) risk) (PlaceShape.bit risk.data 213 != 0)
    cost.toNat total.toNat

structure Amounts (msg : Bytes) (ip : Raw) (prior cost total : Ptr) : Prop where
  backed : total ≤ word ip 45
  grows : prior < total
  holds : prior.toNat + cost.toNat + (fee msg).toNat = total.toNat
  posted : total - prior - fee msg = cost

theorem previous (ok : Valid e msg book ip prior) : prior ≤ word ip 137 := by
  rw [UInt64.le_iff_toNat_le]
  obtain ⟨creation,replacement⟩ := PlacementRequestTerms.reservation ok
  by_cases fresh : rev msg = 0
  · rw [(creation fresh).2]
    exact Nat.le_refl _
  · have := replacement fresh
    omega

theorem funded {a : Ptr} {risk : Raw} {cost next : Int} (im : BytesAt v a msg)
    (size : 152 ≤ msg.length) (quote : charge msg risk ip prior = some (cost,next)) :
    ∃ c n : Ptr, cost = c.toNat ∧ next = n.toNat ∧
      Price msg risk ip prior c n ∧ Amounts msg ip prior c n := by
  obtain ⟨lo,_,balance,up,backed,hi⟩ := PlacementCharge.funded quote
  have fk := read64 im 84 (by omega)
  have same : (fee msg).toNat = Wire.read msg 84 8 := by
    rw [fee,PlaceTerms.word,← fk,UInt64.ofNat_toNat]
  rw [PlacementCharge.fee,← same] at balance
  have fits : cost.toNat < 2^64 := by omega
  have wide : next.toNat < 2^64 := by omega
  let c := UInt64.ofNat cost.toNat
  let n := UInt64.ofNat next.toNat
  have hc : cost = (c.toNat : Int) := by
    unfold c; rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fits];omega
  have hn : next = (n.toNat : Int) := by
    unfold n; rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt wide];omega
  refine ⟨c,n,hc,hn,?_,UInt64.le_iff_toNat_le.mpr (by omega),UInt64.lt_iff_toNat_lt.mpr
    (by omega),by omega,?_⟩
  · rw [hc,hn] at quote
    exact PlacementCharge.exactQuote.mp quote
  · have first : (n-prior).toNat = n.toNat - prior.toNat := u64_sub_toNat_noWrap (by omega)
    have second : (n-prior-fee msg).toNat = (n-prior).toNat - (fee msg).toNat :=
      u64_sub_toNat_noWrap (by omega)
    apply UInt64.toNat_inj.mp
    omega

end Program.PlacementPostingPrice
