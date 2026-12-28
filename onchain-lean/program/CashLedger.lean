import CashCommit
import FundChunk

namespace Program.CashLedger
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts CashEntry OwnerImage OwnerEvents FundSpec CashPlan ObserveWrite CashStore

/-! The host writes the settlement amount when rendering a ledger.
On the nine-account path this just reproduces the original eight bytes. -/
theorem same {s : SvmState} {p : Ptr} {xs : Bytes} {v : UInt64}
    (im : BytesAt s p xs) (i : Nat) (size : i+8 ≤ xs.length)
    (eq : s.readU64 (p+UInt64.ofNat i) = v) : write64 xs i v = xs := by
  have piece := FundChunk.part im i 8 size
  have len : ((xs.drop i).take 8).length = 8 := by simp;omega
  have bytes := ObserveRiskWrite.load64 piece len
  rw [eq] at bytes
  rw [write64,Wire.put,width,bytes,List.append_assoc,← List.drop_drop,
    List.take_append_drop,List.take_append_drop]

variable {s t : SvmState} {mp lp : Ptr} {m l : Raw} {b : Balances}

theorem render (im : Images s mp lp m l b) (n : UInt64) (w : Bool) (wallet : UInt64) :
    writeLedger l.data (post b n w wallet) = ledger l (post b n w wallet) := by
  have size := im.ls
  let active := (post b n w wallet).funds.active
  have src := StoreImage.word im.la 44 active (by omega)
  have value := (CashBump.unchanged (j := 60) (a := l) src.data (by omega)
    (by omega) (by decide)).trans im.pool
  have keep := same src.data 60 (by rw [length64 _ _ _ (by omega)];omega) value
  unfold writeLedger ledger
  exact congrArg (fun xs => write64 xs 68 (post b n w wallet).ledgerSeq) keep

theorem balances (h : Stores s t mp lp (margin m b) (ledger l b))
    (ms : m.data.length = 1698) (ls : l.data.length = 76) :
    t.readU64 (mp+83) = b.funds.cash ∧ t.readU64 (mp+101) = b.marginSeq ∧
    t.readU64 (lp+44) = b.funds.active ∧ t.readU64 (lp+68) = b.ledgerSeq := by
  have left := length64 m.data 83 b.funds.cash (by omega)
  have right := length64 l.data 44 b.funds.active (by omega)
  have a := read64 h.ma 83 (by rw [h.ms];decide)
  have b1 := read64 h.ma 101 (by rw [h.ms];decide)
  have c := read64 h.la 44 (by rw [h.ls];decide)
  have d := read64 h.la 68 (by rw [h.ls];decide)
  rw [margin,disjoint64 _ 101 _ (by omega) _ _ (by decide),read_write64 _ _ _ (by omega)] at a
  rw [margin,read_write64 _ _ _ (by omega)] at b1
  rw [ledger,disjoint64 _ 68 _ (by omega) _ _ (by decide),read_write64 _ _ _ (by omega)] at c
  rw [ledger,read_write64 _ _ _ (by omega)] at d
  exact ⟨UInt64.toNat_inj.mp a,UInt64.toNat_inj.mp b1,UInt64.toNat_inj.mp c,UInt64.toNat_inj.mp d⟩

end Program.CashLedger
