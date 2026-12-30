import FirmFields

namespace Program.FirmReprice
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}
open FirmFields

theorem repriced (size : book.data.length = 1750) (fit : room book true)
    (live : current e actor book msg true) :
    Effect e book (changed e book msg true) msg true := by
  simp only [room,Bool.and_eq_true,Bool.true_or,and_true,decide_eq_true_eq] at fit
  simp only [current,ite_true,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at live
  let n := word book 114+1
  let price := value msg 16
  let one := write64 book.data 114 n
  let two := write64 one 130 price
  let three := write64 two 154 e.slot
  let final := write64 three 162 e.time
  have f : 114+8 ≤ book.data.length := by omega
  have l : one.length = 1750 := (length64 _ _ _ f).trans size
  have g : 130+8 ≤ one.length := by omega
  have k : two.length = 1750 := (length64 _ _ _ g).trans l
  have j : 154+8 ≤ two.length := by omega
  have q : three.length = 1750 := (length64 _ _ _ j).trans k
  have z : 162+8 ≤ three.length := by omega
  have early (i w : Nat) (hi : i+w ≤ 154) : Wire.read final i w = Wire.read two i w :=
    (disjoint64 three 162 e.time z i w (.inl (by omega))).trans
      (disjoint64 two 154 e.slot j i w (.inl hi))
  have before (i w : Nat) (hi : i+w ≤ 130) : Wire.read final i w = Wire.read one i w :=
    (early i w (by omega)).trans (disjoint64 one 130 price g i w (.inl hi))
  have start (i w : Nat) (hi : i+w ≤ 114) : Wire.read final i w = Wire.read book.data i w :=
    (before i w (by omega)).trans (disjoint64 book.data 114 n f i w (.inl hi))
  have keep (i w : Nat) (sep : (138 ≤ i ∧ i+w ≤ 154) ∨ 170 ≤ i) :
      Wire.read final i w = Wire.read book.data i w := by
    have skip : Wire.read final i w = Wire.read two i w := by
      rcases sep with mid|late
      · exact early _ _ mid.2
      exact (disjoint64 three 162 e.time z i w (.inr late)).trans
        (disjoint64 two 154 e.slot j i w (.inr (by omega)))
    exact skip.trans ((disjoint64 one 130 price g i w (.inr (by omega))).trans
      (disjoint64 book.data 114 n f i w (.inr (by omega))))
  have seq : Wire.read final 114 8 = n.toNat :=
    (before _ _ (by decide)).trans (read_write64 _ _ _ f)
  have amt : Wire.read final 130 8 = price.toNat :=
    (early _ _ (by decide)).trans (read_write64 _ _ _ g)
  have slot : Wire.read final 154 8 = e.slot.toNat :=
    (disjoint64 three 162 e.time z 154 8 (.inl (by decide))).trans (read_write64 _ _ _ j)
  have time : Wire.read final 162 8 = e.time.toNat := read_write64 _ _ _ z
  have depth : Wire.read final 122 8 = Wire.read book.data 122 8 :=
    (before _ _ (by decide)).trans (disjoint64 book.data 114 n f 122 8 (.inr (by decide)))
  change Effect e book {book with data := final} msg true
  simp only [Effect,ite_true,word,byte,seq,amt,slot,time,depth,UInt64.ofNat_toNat,
    start 106 8 (by decide),keep 186 1 (by decide),keep 138 8 (by decide),keep 146 8 (by decide)]
  refine ⟨?_,trivial,?_,?_,trivial,live.1.1,rfl,trivial,trivial,live.2.1.2,live.2.2,keep⟩
  · exact u64_add_ofNat_toNat_noWrap (k := 1) fit
  · exact (tail (x := e.time) z 187 (by decide)).trans
      ((tail (x := e.slot) j 187 (by decide)).trans
        ((tail (x := price) g 187 (by decide)).trans (tail (x := n) f 187 (by decide))))
  · exact fun i w hi => start i w (by omega)

end Program.FirmReprice
