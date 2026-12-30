import Venue.OwnerContract

/-! The closing and spending predicates must account for every economic
field in each slot. Offsets include the four-byte market and skip generation. -/
namespace Venue.OwnerFrame
open Wire CashWire OwnerContract

theorem zeroAppend (a b : Bytes) : decode (a ++ b) = 0 ↔ decode a = 0 ∧ decode b = 0 := by
  induction a with
  | nil => simp [decode]
  | cons x xs ih =>
    simp [decode, Nat.mul_eq_zero, ih, and_assoc]

theorem zeroRange (xs : Bytes) (i a b : Nat) :
    read xs i (a+b) = 0 ↔ read xs i a = 0 ∧ read xs (i+a) b = 0 := by
  simp only [Wire.read,List.take_add,List.drop_drop,zeroAppend]

def Unencumbered (xs : Bytes) (base : Nat) : Prop :=
  read xs (base+4) 8 = 0 ∧ read xs (base+12) 16 = 0 ∧ read xs (base+28) 16 = 0 ∧
  read xs (base+44) 16 = 0 ∧ read xs (base+60) 16 = 0 ∧ read xs (base+84) 8 = 0 ∧
  read xs (base+92) 4 = 0

theorem unencumbered_iff (xs : Bytes) (i : Nat) :
    (read xs (i+4) 72 = 0 ∧ read xs (i+84) 12 = 0) ↔ Unencumbered xs i := by
  rw [zeroRange xs _ 8 64,zeroRange xs _ 16 48,zeroRange xs _ 16 32,
    zeroRange xs _ 16 16,zeroRange xs _ 8 4]
  simp only [Unencumbered,and_assoc,Nat.add_assoc]

theorem everySlot (m : Raw) : Clear m ↔ word m 91 = 0 ∧
    word m (154 + 96*read m.data 150 4) = 0 ∧
    ∀ i, i < read m.data 150 4 → Unencumbered m.data (154 + 96*i) := by
  simp only [Clear,unencumbered_iff]

theorem position (p : Raw) : Flat p ↔ Unencumbered p.data 53 :=
  unencumbered_iff p.data 53

theorem inactive (xs : Bytes) (flag off : Nat) (s : UInt64)
    (h : off + 8 ≤ xs.length) (sep : flag+1 ≤ off) :
    let out := put (write64 xs off s) flag [1]
    out.length = xs.length ∧ read out flag 1 = 1 ∧ read out off 8 = s.toNat ∧
    ∀ j n, (j+n ≤ flag ∨ flag+1 ≤ j) → (j+n ≤ off ∨ off+8 ≤ j) →
      read out j n = read xs j n := by
  have len := length64 xs off s h
  have fits : flag + [(1 : UInt8)].length ≤ (write64 xs off s).length := by simp [len]; omega
  refine ⟨(overwrite _ _ _ fits).1.trans len,?_,?_,?_⟩
  · unfold Wire.read
    exact congrArg decode (overwrite _ _ _ fits).2.2.1
  · rw [disjointPut _ _ _ _ _ fits (Or.inr sep),read_write64 _ _ _ h]
  · intro j n hf hs
    rw [disjointPut _ _ _ _ _ fits hf,disjoint64 _ _ _ h j n hs]

theorem closedMargin {m post : Raw} (size : m.data.length = 1698)
    (h : Owner.closeMargin m = some post) :
    byte post 82 = 1 ∧ post.account = m.account ∧ post.data.length = 1698 ∧
    (word post 101).toNat = (word m 101).toNat + 1 ∧ word post 83 = 0 ∧
    (∀ r o, Owner.margin r o post = false) ∧
    ∀ j n, (j+n ≤ 82 ∨ 83 ≤ j) → (j+n ≤ 101 ∨ 109 ≤ j) →
      read post.data j n = read m.data j n := by
  obtain ⟨_,_,hc,_,s,hs,rfl⟩ := Owner.retireMargin.mp h
  obtain ⟨len,flag,seq,frame⟩ := inactive m.data 82 101 s (by omega) (by decide)
  refine ⟨?_,rfl,len.trans size,?_,?_,?_,frame⟩
  · simp only [byte,flag]; rfl
  · simp only [word,seq,UInt64.ofNat_toNat] at *
    exact hs
  · simp only [word,frame 83 8 (by decide) (by decide)]
    exact hc
  · intro r o
    simp [Owner.margin,byte,flag]

theorem closedChild {m p parent child : Raw} (ms : m.data.length = 1698) (ps : p.data.length = 157)
    (h : Owner.closeIsolated m p = some (parent,child)) :
    byte child 44 = 1 ∧ child.account = p.account ∧ child.data.length = 157 ∧
    (word child 129).toNat = (word p 129).toNat + 1 ∧ word child 45 = 0 ∧
    word child 149 = word p 149 ∧ (∀ r o a, Owner.isolated r o a child = false) ∧
    (word parent 101).toNat = (word m 101).toNat + 1 ∧
    read parent.data 99 2 + 1 = read m.data 99 2 ∧ word parent 83 = word m 83 ∧
    (∀ j n, (j+n ≤ 44 ∨ 45 ≤ j) → (j+n ≤ 129 ∨ 137 ≤ j) →
      read child.data j n = read p.data j n) ∧
    ∀ j n, (j+n ≤ 99 ∨ 109 ≤ j) → read parent.data j n = read m.data j n := by
  obtain ⟨hc,_,hn,g,s,hg,hs,rfl,rfl⟩ := Owner.retirePosition.mp h
  obtain ⟨len,flag,seq,frame⟩ := inactive p.data 44 129 g (by omega) (by decide)
  have mb : 101 + 8 ≤ m.data.length := by omega
  have ml := length64 m.data 101 s mb
  let v := encode 2 (read m.data 99 2 - 1)
  have w : v.length = 2 := width _ _
  have fits : 99 + v.length ≤ (write64 m.data 101 s).length := by omega
  have parentFrame (j n : Nat) (hj : j+n ≤ 99 ∨ 109 ≤ j) :
      Wire.read (put (write64 m.data 101 s) 99 v) j n = Wire.read m.data j n := by
    rw [disjointPut _ _ _ _ _ fits (by omega),disjoint64 _ _ _ mb j n (by omega)]
  refine ⟨?_,rfl,len.trans ps,?_,?_,?_,?_,?_,?_,?_,frame,parentFrame⟩
  · simp only [byte,flag]; rfl
  · simp only [word,seq,UInt64.ofNat_toNat] at *
    exact hg
  · simp only [word,frame 45 8 (by decide) (by decide)]
    exact hc
  · simp only [word,frame 149 8 (by decide) (by decide)]
  · intro r o a
    simp [Owner.isolated,byte,flag]
  · simp only [word]
    rw [disjointPut _ _ _ _ _ fits (by omega),read_write64 _ _ _ mb,UInt64.ofNat_toNat]
    exact hs
  · have bound : Wire.read m.data 99 2 < 256^2 := by
      unfold Wire.read
      generalize hx : m.data.drop 99 = xs
      rcases xs with _|⟨a,_|⟨b,tail⟩⟩
      · decide
      · have := a.toNat_lt
        simp [List.take,decode]
        omega
      · have := a.toNat_lt
        have := b.toNat_lt
        simp [List.take,decode]
        omega
    rw [read_put _ _ _ _ (by omega) (by omega)]
    omega
  · exact congrArg UInt64.ofNat (parentFrame 83 8 (by decide))

end Venue.OwnerFrame
