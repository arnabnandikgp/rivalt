import CollectPoolSweep
import CashDirect

namespace Program.WithdrawBuffers
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents
open CashAccountsRead CashEntry CashDecoded CashPlan CashRoute CashReturn CashEffects
open CollectRows CollectBefore CollectPortfolioEnd CollectFundsEnd CollectPoolLocator

/-! Read-only input areas used by the withdrawal after collection.
The ranges refer only to the initial serialized layout. -/
def mp (p : Slots) := AccountView.dataPtr p.m
def lp (p : Slots) := AccountView.dataPtr p.l

structure Safe (d : Layout) (p : Slots) (a : Ptr) (n : Nat) : Prop where
  fits : a.toNat+n < 2^64
  keep : ∀ j : Ptr, a.toNat ≤ j.toNat → j.toNat < a.toNat+n →
    CollectPoolSweep.Protected d (mp p) (lp p) j

structure Order (d : Layout) (p : Slots) : Prop extends CashReturn.Order p where
  headers : ∀ a ∈ [p.o,p.d,p.m,p.l,p.mint,p.auth,p.v,p.w,p.tok], Safe d p a 88
  program : Safe d p p.pid 32
  domain : Safe d p (AccountView.dataPtr p.d) 82
  mint : Safe d p (AccountView.dataPtr p.mint) 82
  vault : Safe d p (AccountView.dataPtr p.v) 165
  wallet : Safe d p (AccountView.dataPtr p.w) 165
  rest : (AccountView.dataPtr p.w).toNat+165 ≤ d.base

variable {s t : SvmState} {p : Slots} {a : Ptr} {d : Layout} {n : Nat}
    {x y : Raw} {bs : Bytes} {k : Key}

theorem Safe.offset (h : Safe d p a n) (off m : Nat) (fit : off+m ≤ n) (pos : 0 < m) :
    Safe d p (a+UInt64.ofNat off) m := by
  have bound := h.fits
  have start : (a+UInt64.ofNat off).toNat = a.toNat+off := u64_add_ofNat_toNat_noWrap (by omega)
  exact ⟨by omega,fun j ge lt => h.keep j (by omega) (by omega)⟩

variable (fr : CollectPoolSweep.Frame d s t (mp p) (lp p)) (low : t.stackSp.toNat ≤ 0x400000000)
include fr in
theorem bytes (h : Safe d p a n) (im : BytesAt s a bs) (len : bs.length = n) : BytesAt t a bs :=
  CollectLogFrame.transport im (fun j ge lt => fr j (h.keep j ge (by omega)))

include fr low in
theorem stored (h : Safe d p a 32) (im : Address.Stored s a k) :
    Address.Stored t a k := by
  have := (h.keep a (Nat.le_refl _) (by omega)).1
  exact ⟨by omega,bytes fr h im.bytes (width ..)⟩

include fr low in
theorem flag (h : Safe d p a 88) (i : Nat) (fit : i < 88) :
    t.readU8 (a+UInt64.ofNat i) = s.readU8 (a+UInt64.ofNat i) ∧
    t.stackSp.toNat ≤ (a+UInt64.ofNat i).toNat := by
  have sub := h.offset i 1 (by omega) (by decide)
  have atByte := sub.keep _ (Nat.le_refl _) (by omega)
  exact ⟨fr _ atByte,Nat.le_trans low atByte.1⟩

include fr low in
theorem metadata (h : Safe d p a 88) (im : OwnerAdmission.Meta s a x)
    (keys : y.account = x.account) (len : y.data.length = x.data.length) :
    OwnerAdmission.Meta t a y := by
  have above := h.keep a (Nat.le_refl _) (by omega)
  have last := h.offset 80 8 (by decide) (by decide)
  refine ⟨Nat.le_trans low above.1,(fr a above).trans im.marker,?_,?_,?_,(flag fr low h 80 (by decide)).2⟩
  · rw [keys];exact stored fr low (h.offset 8 32 (by decide) (by decide)) im.address
  · rw [keys];exact stored fr low (h.offset 40 32 (by decide) (by decide)) im.program
  · rw [len];exact bytes fr last im.length (width ..)

include fr low in
theorem image (h : Safe d p a 88) (im : GovernInput.Image s a x)
    (keys : y.account = x.account) (len : y.data.length = x.data.length)
    (exe : y.executable = x.executable) (data : BytesAt t (AccountView.dataPtr a) y.data) :
    GovernInput.Image t a y := by
  have top := h.fits
  have off : (AccountView.dataPtr a).toNat = a.toNat+88 :=
    u64_add_ofNat_toNat_noWrap (k := 88) (by omega)
  have f := flag fr low h 2 (by decide)
  have lo := (h.keep a (Nat.le_refl _) (by omega)).1
  refine ⟨metadata fr low h im.info keys len,by omega,data,?_,f.2,exe.trans im.dataAccount⟩
  rw [keys]
  exact (not_congr (iff_of_eq (congrArg (· = 0) f.1))).trans im.writable

def staged (src : Rows) (out : Cross.Stage) (bal : Balances) : Rows :=
  {src with m := settledMargin out bal, l := posted src.l bal}

variable {src : Rows} {out : Cross.Stage} {bal : Balances} {r : Runtime}

include fr low in
theorem reloaded (o : Order d p) (im : Images s p r src)
    (funds : CashStore.Images t (mp p) (lp p) (settledMargin out bal) (posted src.l bal) bal)
    (acct : out.margin.account = src.m.account) (exe : out.margin.executable = src.m.executable) :
    Images t p r (staged src out bal) := by
  have hs := flag fr low (o.headers p.o (by simp)) 1 (by decide)
  have ht := flag fr low (o.headers p.tok (by simp)) 3 (by decide)
  have signer : t.readU8 (p.o+ABI.accIsSignerOffset) = s.readU8 (p.o+ABI.accIsSignerOffset) := hs.1
  have program : t.readU8 (p.tok+ABI.accIsExecutableOffset) = s.readU8 (p.tok+ABI.accIsExecutableOffset) := ht.1
  refine ⟨stored fr low o.program im.id,im.canonical,
    metadata fr low (o.headers p.o (by simp)) im.owner rfl rfl,?_,
    metadata fr low (o.headers p.auth (by simp)) im.authority rfl rfl,
    metadata fr low (o.headers p.tok (by simp)) im.token rfl rfl,?_,ht.2,?_,?_,?_,?_,?_,?_,
    im.ds,funds.ms,funds.ls,im.fs,im.vs,im.ws⟩
  · rw [signer];exact im.signed
  · rw [program];exact im.exec
  · exact image fr low (o.headers p.d (by simp)) im.d rfl rfl rfl (bytes fr o.domain im.d.bytes im.ds)
  · exact image fr low (o.headers p.m (by simp)) im.m acct (funds.ms.trans im.ms.symm) exe funds.ma
  · exact image fr low (o.headers p.l (by simp)) im.l rfl (funds.ls.trans im.ls.symm) rfl funds.la
  · exact image fr low (o.headers p.mint (by simp)) im.mint rfl rfl rfl (bytes fr o.mint im.mint.bytes im.fs)
  · exact image fr low (o.headers p.v (by simp)) im.v rfl rfl rfl (bytes fr o.vault im.v.bytes im.vs)
  · exact image fr low (o.headers p.w (by simp)) im.w rfl rfl rfl (bytes fr o.wallet im.w.bytes im.ws)

theorem decoded (funds : CashStore.Images t (mp p) (lp p) (settledMargin out bal) (posted src.l bal) bal)
    (vault : bal.funds.vault = (balances src).funds.vault) (wallet : bal.wallet = (balances src).wallet) :
    balances (staged src out bal) = bal := by
  change Balances.mk ⟨word (settledMargin out bal) 83,word (posted src.l bal) 44,word (posted src.l bal) 52,
    word (posted src.l bal) 60,(balances src).funds.vault⟩ (balances src).wallet
    (word (posted src.l bal) 68) (word (settledMargin out bal) 101) = bal
  rw [funds.cash,funds.active,funds.fees,funds.pool,funds.first,funds.second,← vault,← wallet]

end Program.WithdrawBuffers
