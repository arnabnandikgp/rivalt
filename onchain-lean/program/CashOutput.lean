import CashFields
import FundEvent

namespace Program.CashOutput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts CashEntry OwnerImage OwnerEvents FundSpec CashPlan ObserveWrite CashStore OwnerEmit

/-! Post-call inputs. The wallet balance is read from the reloaded
token account. Keys and header fields come from the checked input. -/
structure View (s : SvmState) (ma lp wa : Ptr) (c : Context) (m : Raw) (wallet : Ptr) : Prop where
  layout : EventBuffer.Layout s
  distinct : ma ≠ wa
  domain : key m 10 = c.domain.key
  owner : key m 42 = c.owner
  margin : Address.Stored s (AccountView.keyPtr ma) c.margin.key
  token : Address.Stored s (AccountView.keyPtr wa) c.wallet.account.key
  balance : Field s (AccountView.dataPtr wa+64) wallet
  low : (AccountView.keyPtr ma).toNat+32 ≤ (AccountView.dataPtr ma).toNat
  mid : (AccountView.dataPtr ma).toNat+1698 ≤ lp.toNat
  high : lp.toNat+76 ≤ (AccountView.keyPtr wa).toNat
  last : (AccountView.keyPtr wa).toNat+32 ≤ (AccountView.dataPtr wa+64).toNat

variable {s t : SvmState} {ma lp wa wallet : Ptr} {c : Context} {m l : Raw} {b : Balances}

theorem identity (sz : m.data.length = 1698) (b : Balances) (i : Nat) (fit : i+32 ≤ 83) :
    key {m with data := margin m b} i = key m i := by
  have n := length64 m.data 83 b.funds.cash (by omega)
  simp only [key,margin]
  rw [disjoint64 _ 101 _ (by omega) i 32 (.inl (by omega)),
    disjoint64 _ 83 _ (by omega) i 32 (.inl fit)]

theorem stored (v : View s ma lp wa c m wallet)
    (ms : m.data.length = 1698) (ls : l.data.length = 76)
    (h : Stores s t (AccountView.dataPtr ma) lp (margin m b) (ledger l b)) (eq : wallet = b.wallet) :
    CashFields.Fields t ma wa c b := by
  have lo := v.low
  have mid := v.mid
  have hi := v.high
  have last := v.last
  have top := v.margin.above
  have sp := h.level
  have lift {p : Ptr} {k : Key} (a : Address.Stored s p k)
      (sep : p.toNat+32 ≤ (AccountView.dataPtr ma).toNat ∨ lp.toNat+76 ≤ p.toNat) :
      Address.Stored t p k := by
    refine ⟨by rw [sp];exact a.above,FundEvent.move a.bytes ?_⟩
    rw [width]
    intro j x y
    exact h.keep _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  have mh : t.stackSp.toNat ≤ (AccountView.dataPtr ma).toNat := by rw [sp];omega
  have domain := OwnerPay.keyAt (a := {m with data := margin m b}) h.ma mh 10 (by
    change 10+32 ≤ (margin m b).length
    rw [h.ms];decide)
  have owner := OwnerPay.keyAt (a := {m with data := margin m b}) h.ma mh 42 (by
    change 42+32 ≤ (margin m b).length
    rw [h.ms];decide)
  rw [identity ms b 10 (by decide),v.domain] at domain
  rw [identity ms b 42 (by decide),v.owner] at owner
  have field (i : Nat) (fit : i+8 ≤ 1698) (x : Ptr)
      (word : t.readU64 (AccountView.dataPtr ma+UInt64.ofNat i) = x) :
      Field t (AccountView.dataPtr ma+UInt64.ofNat i) x := by
    have bound := lp.toNat_lt
    have addr : (AccountView.dataPtr ma+UInt64.ofNat i).toNat = (AccountView.dataPtr ma).toNat+i :=
      u64_add_ofNat_toNat_noWrap (by omega)
    exact ⟨by omega,by omega,word⟩
  have read := CashLedger.balances h ms ls
  refine ⟨⟨by rw [sp];exact v.layout.room,by rw [sp];exact v.layout.below,by rw [sp];exact v.layout.aligned⟩,v.distinct,domain,owner,
    lift v.margin (.inl lo),lift v.token (.inr hi),field 101 (by decide) _ read.2.1,
    field 83 (by decide) _ read.1,by rw [sp];exact v.balance.above,v.balance.fits,?_⟩
  have keep : t.readU64 (AccountView.dataPtr wa+64) = s.readU64 (AccountView.dataPtr wa+64) := by
    apply MemBytes.readU64_of_mem_eq v.balance.fits
    intro j x _
    exact h.keep _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  rw [keep,v.balance.value,eq]

end Program.CashOutput
