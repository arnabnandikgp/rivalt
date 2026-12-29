import BankWithdrawalOrder

namespace Program.BankWithdrawalAlign
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open CollectGroup CollectPrefix CollectRows CollectSite CollectPortfolio
variable {book : Book} {base v : SvmState} {size : Nat} {cnt value : Ptr}

def Aligned (s t : SvmState) := t.stackSp.toNat % 8 = s.stackSp.toNat % 8

theorem one (h : Initial book base size) (cap : i < size) (init : Built book base i s)
    (ok : CollectBlock.one book i s = .ok () t) : Aligned s t := by
  have addresses := h.maps i cap s init
  obtain ⟨rows,prefixOk,mem⟩ := init
  have max := h.cap
  have len := prefixOk.parsed.size
  have ord := CollectOrder.check mem.site (i := i) (by omega)
  have prep := CollectSlot.checked mem.site (room h cap mem) addresses (by omega)
    (bounded rows prefixOk.valid) (by omega)
  rw [CollectBlock.one,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,first,last⟩ := ok
  have same := (ord.committed first).2
  subst u
  obtain ⟨_,_,step⟩ := (prep.committed last).2
  have level := step.level
  unfold Aligned
  split at level <;> omega

theorem segment (h : Initial book base cnt.toNat) (limit : i+k ≤ 16)
    (init : Built book base (min cnt.toNat i) s)
    (ok : block book.ctx (CollectSerialized.slot book.p i) (cell book i) cnt i k s = .ok () t) :
    Aligned s t := by
  induction k generalizing i s with
  | zero => cases ok;rfl
  | succ k ih =>
    rw [block] at ok
    split at ok
    · cases ok;rfl
    next more =>
      have eq : (UInt64.ofNat i).toNat = i := by
        rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
      rw [UInt64.le_iff_toNat_le,eq] at more
      rw [show min cnt.toNat i = i by omega] at init
      rw [← (CollectBlock.offsets book i).1,← (CollectBlock.offsets book i).2,
        ← GovernRole.assoc,bind_ok_iff,OwnerContext.one] at ok
      obtain ⟨u,step,rest⟩ := ok
      have cap : i < cnt.toNat := by omega
      have built := ((CollectBlock.step h cap init).committed step).2
      have next := ih (i := i+1) (s := u) (by omega)
        (by rwa [show min cnt.toNat (i+1) = i+1 by omega]) rest
      exact Eq.trans next (one h cap init step)

end Program.BankWithdrawalAlign
