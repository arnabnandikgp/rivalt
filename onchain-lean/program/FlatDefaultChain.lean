import FlatDefaultFrame
import StoreImage
import WideMemory
import SweepFeesEligible

namespace Program.FlatDefaultChain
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
open StoreImage (Updated)
open WideMemory (Fits Stored value)
open WideValue (join)
open SweepFeesMath (plus minus)
open SweepFeesEligible (load)
open CollectSequence (bind)
variable {a d more : Bytes} {off i n0 size0 : Nat} {x y : Ptr}

/-- A stream of ordered stores to one account. Track the remaining
original bytes used by later adds and sequence updates. -/
structure Chain (s t : SvmState) (p : Ptr) (a d : Bytes) (off : Nat) : Prop where
  out : Updated s t p d
  level : t.stackSp = s.stackSp
  len : d.length = a.length
  tail : ∀ j k, off ≤ j → Wire.read d j k = Wire.read a j k

theorem init (im : BytesAt s p a) : Chain s s p a a 0 :=
  ⟨⟨im,fun _ _ => rfl,rfl⟩,rfl,rfl,fun _ _ _ => rfl⟩

theorem Chain.next (h : Chain s t p a d off) (room : i+size0 ≤ a.length)
    (prior : off ≤ i) (op : Updated t u p (put d i (encode size0 n0)))
    (stack : u.stackSp = t.stackSp) :
    Chain s u p a (put d i (encode size0 n0)) (i+size0) := by
  have fit : i+(encode size0 n0).length ≤ d.length := by rw [width,h.len];exact room
  have eq := (overwrite _ _ _ fit).1
  refine ⟨StoreImage.compose h.out op eq.symm,stack.trans h.level,eq.trans h.len,?_⟩
  intro j k ge
  rw [disjointPut d _ i j k fit (.inr (by rw [width];exact ge)),h.tail j k (by omega)]

theorem Chain.word (h : Chain s t p a d off) (i : Nat) (x : Ptr) (n : Nat)
    (eq : x.toNat = n) (room : i+8 ≤ a.length) (prior : off ≤ i := by decide) :
    ∃ u, storeU64 p (UInt64.ofNat i) x t = .ok () u ∧
      Chain s u p a (put d i (encode 8 n)) (i+8) := by
  subst n
  exact ⟨_,rfl,h.next room prior (StoreImage.word h.out.data i x (by rw [h.len];exact room)) rfl⟩

theorem Chain.bump (h : Chain s t p a d off) (i : Nat) (room : i+8 ≤ a.length)
    (fit : Wire.read a i 8 + 1 < 2^64) (prior : off ≤ i := by decide) :
    ∃ u, FlatDefault.step p (UInt64.ofNat i) t = .ok () u ∧
      Chain s u p a (put d i (encode 8 (Wire.read a i 8 + 1))) (i+8) := by
  have read := read64 h.out.data i (by rw [h.len];exact room)
  rw [h.tail i 8 prior] at read
  rw [FlatDefault.step,load]
  exact h.word i _ _ (by rw [plus (by rw [read,UInt64.toNat_one];exact fit),read,UInt64.toNat_one])
    room prior

theorem Chain.double (h : Chain s t p a d off) (i : Nat) (x y : Ptr) (n : Nat)
    (eq : join x y = n) (room : i+16 ≤ a.length) (prior : off ≤ i := by decide) :
    ∃ u, Wide.set (p+UInt64.ofNat i) x y t = .ok () u ∧
      Chain s u p a (put d i (encode 16 n)) (i+16) := by
  have len := h.len
  have size := h.out.data.fits
  have lim : Fits (p+UInt64.ofNat i) := by
    unfold Fits
    rw [u64_add_ofNat_toNat_noWrap (by omega : p.toNat+i < 2^64)]
    omega
  obtain ⟨run,st⟩ := WideMemory.set t (p+UInt64.ofNat i) x y lim
  refine ⟨_,run,h.next room prior ?_ st.level⟩
  apply StoreImage.put h.out.data i _ (by rw [width,len];exact room) (by rw [width];decide)
  · have im := WideMemory.bytes (WideMemory.put t (p+UInt64.ofNat i) x y) _ lim
    rw [st.eq,eq] at im
    exact im.data
  · rw [width];exact st.keep
  · exact st.quiet

theorem Chain.add (h : Chain s t p a d off) (i : Nat) (x y : Ptr) (n : Nat)
    (eq : join x y = n) (room : i+16 ≤ a.length) (fit : Wire.read a i 16 + n < 2^128)
    (prior : off ≤ i := by decide) :
    ∃ u, FlatDefault.plus (p+UInt64.ofNat i) x y t = .ok () u ∧
      Chain s u p a (put d i (encode 16 (Wire.read a i 16 + n))) (i+16) := by
  have read := WideMemory.read h.out.data i (by rw [h.len];exact room)
  rw [h.tail i 16 prior] at read
  unfold value at read
  let z := t.readU64 (p+UInt64.ofNat i)
  let k := t.readU64 (p+UInt64.ofNat i+8)
  have exactSum : join (FlatDefaultPlan.loSum x z) (FlatDefaultPlan.hiSum x y z k) =
      Wire.read a i 16 + n := by
    unfold FlatDefaultPlan.loSum FlatDefaultPlan.hiSum z k
    rw [WideValue.add,read,eq,Nat.add_comm n,Nat.mod_eq_of_lt fit]
  rw [FlatDefault.plus,load,load,UInt64.add_zero]
  exact h.double i _ _ _ exactSum room prior

end Program.FlatDefaultChain
