import LaneEndStore

namespace Program.LaneEndLedger
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire LaneEndCredit
variable {s t : SvmState} {m l amount : Ptr} {ma cash : Raw}

def ledger (a : Raw) : Ledger :=
  ⟨read a.data 44 8,read a.data 52 8,read a.data 60 8,read a.data 68 8⟩

def record (a : Raw) (y : Ledger) :=
  set (set (set a 44 8 y.active) 60 8 y.settlement) 68 8 y.sequence

def apply (s : SvmState) (l active pool seq : Ptr) :=
  ((s.writeU64 (l+68) seq).writeU64 (l+60) pool).writeU64 (l+44) active

theorem written (a : BytesAt s l cash.data) (size : cash.data.length = 76)
    (active pool seq : Ptr) :
    StoreImage.Updated s (apply s l active pool seq) l
      (write64 (write64 (write64 cash.data 44 active) 60 pool) 68 seq) := by
  have e := StoreImage.word a 68 seq (by omega)
  have f := StoreImage.word e.data 60 pool (by rw [length64 _ _ _ (by omega)];omega)
  have le := length64 cash.data 68 seq (by omega)
  have lf := length64 (write64 cash.data 68 seq) 60 pool (by omega)
  have g := StoreImage.word f.data 44 active (by omega)
  have lg := length64 (write64 (write64 cash.data 68 seq) 60 pool) 44 active (by omega)
  have r := StoreImage.compose (StoreImage.compose e f lf.symm) g lg.symm
  rw [LaneEndStore.words _ active pool 44 60 (by decide) (by omega),
    LaneEndStore.words _ active seq 44 68 (by decide) (by omega),
    LaneEndStore.words _ pool seq 60 68 (by decide) (by rw [length64 _ _ _ (by omega)];omega)] at r
  exact r

structure Layout (s : SvmState) (m l : Ptr) (ma cash : Raw) : Prop where
  account : BytesAt s m ma.data
  acctSize : ma.data.length = 1698
  balances : BytesAt s l cash.data
  size : cash.data.length = 76
  apart : m.toNat + 1698 ≤ l.toNat ∨ l.toNat + 76 ≤ m.toNat

variable (h : Layout s m l ma cash)
include h

theorem untouched (active pool seq : Ptr) :
    BytesAt (apply s l active pool seq) m ma.data := by
  apply CreateStore.preserved (written h.balances h.size active pool seq) h.account
  have z := h.size
  rw [length64 _ _ _ (by rw [length64 _ _ _ (by rw [length64 _ _ _ (by omega)];omega),
    length64 _ _ _ (by omega)];omega),
    length64 _ _ _ (by rw [length64 _ _ _ (by omega)];omega),length64 _ _ _ (by omega),
    z,h.acctSize]
  exact h.apart.symm

end Program.LaneEndLedger
