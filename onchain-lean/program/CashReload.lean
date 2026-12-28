import CashCall

namespace Program.CashReload
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan

/-! The ordinary SPL contract may change only the two balances.
Prove that the resulting records still pass both token checks. -/
def paid (a : Raw) (n : Ptr) : Raw := {a with data := write64 a.data 64 n}

def result (y : Rows) (wallet vault : Ptr) : Rows :=
  {y with w := paid y.w wallet, v := paid y.v vault}

variable {s t : SvmState} {p : Slots} {y : Rows} {r : Runtime}
    {wallet vault n : Ptr} {a : Raw} {tok mint auth : Key}

theorem size (h : a.data.length = 165) (n : Ptr) : (paid a n).data.length = 165 :=
  (length64 a.data 64 n (by omega)).trans h

theorem balance (h : a.data.length = 165) (n : Ptr) : word (paid a n) 64 = n := by
  simp only [word,paid,read_write64 a.data 64 n (by omega),UInt64.ofNat_toNat]

theorem token (h : CashToken.Token a tok mint auth) (n : Ptr) :
    CashToken.Token (paid a n) tok mint auth := by
  obtain ⟨wr,id,sz,mk,ak,flag⟩ := h
  refine ⟨wr,id,size sz n,?_,?_,?_⟩
  · simp only [key,paid,disjoint64 a.data 64 n (by omega) 0 32 (by decide)]
    exact mk
  · simp only [key,paid,disjoint64 a.data 64 n (by omega) 32 32 (by decide)]
    exact ak
  · simp only [byte,paid,disjoint64 a.data 64 n (by omega) 108 1 (by decide)]
    exact flag

structure Reload (t : SvmState) (p : Slots) (y : Rows) (wallet vault : Ptr) : Prop where
  v : Image t p.v (paid y.v vault)
  w : Image t p.w (paid y.w wallet)
  program : Address.Stored t (AccountView.keyPtr p.tok) y.tok.account.key
  asset : Address.Stored t (AccountView.keyPtr p.mint) y.mint.account.key
  authority : Address.Stored t (AccountView.keyPtr p.auth) y.auth.account.key
  owner : Address.Stored t (AccountView.keyPtr p.o) y.o.account.key

theorem recheck (h : Reload t p y wallet vault) (pre : Tokens y) :
    checkTokens p t = .ok () t := by
  have ok : Tokens (result y wallet vault) := ⟨token pre.1 vault,token pre.2 wallet⟩
  exact (tokens (p := p) (y := result y wallet vault) h.v h.w ok.1.2.2.1 ok.2.2.2.1
    h.program h.asset h.authority h.owner).mpr ⟨ok,rfl⟩

theorem read {j : Ptr} (h : Image t j (paid a n)) (sz : a.data.length = 165) :
    OwnerEmit.Field t (AccountView.dataPtr j+64) n := by
  have fits := h.bytes.fits
  rw [size sz] at fits
  have step : (AccountView.dataPtr j+64).toNat = (AccountView.dataPtr j).toNat+64 :=
    u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have hi := h.above
  exact ⟨by omega,by omega,(OwnerRead.wordAt h.bytes 64 (by rw [size sz];decide)).trans (balance sz n)⟩

end Program.CashReload
