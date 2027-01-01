import FlatDefaultFrame
import FlatDefaultReserve

namespace Program.FlatDefaultBalances
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultSpace (Space)
open FlatDefaultData (Data Width)
open FlatDefaultBudget (charges residues nfit rfit)
open FlatDefaultReserve (atom returned)
open FlatDefaultToken (Transfer Called Drawn Returned Service)
open FlatDefaultFrame (Stable stable refundInput)
open FlatDefaultPackets (returnPayment)
open FlatDefaultSeedsTable (payout)
open SweepFeesMath (plus minus)
open LaneEndSigns (wordNat)
open SweepFeesEligible (load)
open FundSpec (Spec)

variable {x y : Ptr}

theorem amount {xs : Bytes} {n : Nat} (bound : 72 ≤ xs.length)
    (bytes : BytesAt s p (put xs 64 (encode 8 n))) (eq : x.toNat = n) :
    s.readU64 (p+64) = x := by
  have len := (overwrite xs (encode 8 n) 64 (by rw [width]; exact bound)).1
  have fit : n < 256^8 := eq ▸ x.toNat_lt
  exact UInt64.toNat_inj.mp ((read64 bytes 64 (by rw [len];exact bound)).trans
    ((read_put xs 64 8 n bound fit).trans eq.symm))

theorem check {n : Nat} (h : Transfer s t q b n) (w : Width b)
    (src : x.toNat = source b - n) (dst : y.toNat = custody b + n) :
    FlatDefault.balances q.v q.w x y t = .ok () t := by
  have a := amount (Nat.le_trans (by decide : 72 ≤ 165) w.v) h.source src
  have d := amount (Nat.le_trans (by decide : 72 ≤ 165) w.w) h.custody dst
  rw [FlatDefault.balances,load,load,a,d]
  simp [SolanaM.require,SolanaM.pure]

abbrev startIn (b : Bundle) := word b.v.raw 64 - atom b
abbrev startOut (b : Bundle) := word b.w.raw 64 + atom b

theorem initial (acc : accounting b) :
    (startIn b).toNat = source b - draw b ∧ (startOut b).toNat = custody b + draw b := by
  have fit := nfit acc.2.2.2.1
  constructor
  · unfold startIn atom
    rw [minus (by rw [wordNat,fit];exact (charges acc.2.2.2.1).2.2),wordNat,fit]
  · unfold startOut atom
    rw [plus (by rw [wordNat,fit];exact acc.2.2.2.2.2.2.2),wordNat,fit]

theorem reverse {d r a c : Nat} (lo : d ≤ a) (hi : a < 2^64) (bound : r ≤ d) :
    a - d + r < 2^64 ∧ r ≤ c+d ∧ a-d+r = a-(d-r) ∧ c+d-r = c+(d-r) := by omega

theorem finalBalances (acc : accounting b) :
    (startIn b + returned b).toNat = source b - net b ∧
      (startOut b - returned b).toNat = custody b + net b := by
  obtain ⟨left,right⟩ := initial acc
  have ref : (returned b).toNat = refund b := rfit acc
  have high : source b < 2^64 := by unfold source;rw [← wordNat];exact UInt64.toNat_lt _
  have rem := residues acc
  obtain ⟨a,c,d,e⟩ := reverse (c:=custody b) (r:=refund b) (charges acc.2.2.2.1).2.2 high
    (Nat.le_trans rem.2.1 rem.1)
  rw [plus (by rw [left,ref];exact a),minus (x:=startOut b) (y:=returned b) (by rw [right,ref];exact c),left,right,ref]
  exact ⟨d,e⟩

end Program.FlatDefaultBalances
