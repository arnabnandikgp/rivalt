import OrderRoute

namespace Program.OrderPair
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Env Row seeds Header Authorized Enough Ready)
open AccountView (ownerPtr)
open GovernInput (Frame keyAfter)
open OrderRefund (settle)
open OrderWrites (Regions Written)
open OrderRoute (body)
variable {s t u : SvmState} {x y pid n : Ptr} {a b : Row} {e : Env}

structure Setup (s : SvmState) (x y pid : Ptr) (a b : Row) (e : Env) : Prop where
  payer : BankSlot.Slot s x a.raw a.funds
  page : BankSlot.Slot s y b.raw b.funds
  id : Address.Stored s pid e.program
  length : ∃ w, s.readU64 (y+80) = w ∧ w.toNat = b.raw.data.length
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  space : 128 ≤ s.stackSp.toNat
  lo : s.stackSp.toNat ≤ x.toNat
  apart : x.toNat+88 ≤ y.toNat
  limit : y.toNat+88+b.raw.data.length < 2^64
  service : Header e a b → OrderAddress.result s y pid = e.derive (seeds b.raw)

theorem seen (f : Frame s t 128) (lo : s.stackSp.toNat ≤ x.toNat) (fit : x.toNat+80 ≤ 2^64) :
    t.readU64 (x+72) = s.readU64 (x+72) :=
  BankFrame.word (q := x) (i := 80) (fun j ge _ => f.keep j (Nat.le_trans lo ge))
    fit 72 (by decide)

variable (q : Setup s x y pid a b e)
include q

theorem region (head : Header e a b) : Regions s x y :=
  ⟨q.lo,q.apart,by have := q.limit;have := head.2.2.2.2.1;omega⟩

theorem header : OrderClose.header x y pid s = .ok () t ↔ Header e a b ∧ t = s := by
  obtain ⟨size,sz,len⟩ := q.length
  exact OrderHeader.read q.payer q.page q.id sz len

theorem authority (head : Header e a b) (f : Frame s t 128) :
    OrderClose.authorized x y n e.height t = .ok () u ↔ n = 2 ∧ Authorized e a b ∧ u = t := by
  have page := OwnerScratch.keepInput q.page.data (Nat.le_trans q.below q.page.high) (GovernInput.below f)
  exact OrderAuthority.control page (keyAfter q.payer.info.address f) head.2.2.2.2.1

theorem credit (f : Frame s t 128) :
    OrderClose.refund x y t =
      if Enough a b then .ok () (settle t x y (a.funds+b.funds))
      else .err Err.arithmeticOverflow t := by
  have lo := q.lo
  have apart := q.apart
  have fit := q.limit
  have base : (ownerPtr y).toNat = y.toNat+40 := u64_add_ofNat_toNat_noWrap (k := 40) (by omega)
  have nz : ownerPtr y ≠ 0 := by
    intro eq
    rw [eq,UInt64.toNat_zero] at base
    omega
  exact OrderRefund.credit ((seen f lo (by omega)).trans q.payer.balance)
    ((seen f (x := y) (by omega) (by omega)).trans q.page.balance) nz

theorem lookup (head : Header e a b) :
    GovernCheck.Spec s (OrderClose.address y pid s) 128
      (e.derive (seeds b.raw) = some b.raw.account.key) := by
  rw [← q.service head]
  exact OrderAddress.lookup q.page.info.address q.space

theorem pair :
    body x y pid n e.height s = .ok () u ↔
      Header e a b ∧ e.derive (seeds b.raw) = some b.raw.account.key ∧ n = 2 ∧
      Authorized e a b ∧ Enough a b ∧
      ∃ t, OrderClose.address y pid s = .ok () t ∧ u = settle t x y (a.funds+b.funds) := by
  simp only [body,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,op,t,addr,v,ctrl,out⟩
    obtain ⟨head,rfl⟩ := (header q).mp op
    have spec := lookup q head
    have f := spec.frame _ addr
    obtain ⟨two,auth,eq⟩ := (authority q head f).mp ctrl
    subst v
    rw [credit q f] at out
    split at out
    · rename_i fit
      cases out
      exact ⟨head,spec.iff.mp ⟨_,addr⟩,two,auth,fit,t,addr,rfl⟩
    · contradiction
  · rintro ⟨head,_,two,auth,fit,t,addr,rfl⟩
    have f := (lookup q head).frame _ addr
    exact ⟨s,(header q).mpr ⟨head,rfl⟩,t,addr,t,
      (authority q head f).mpr ⟨two,auth,rfl⟩,by rw [credit q f,ite_eq_left fit]⟩

theorem agreed (diff : a.raw.account.key ≠ b.raw.account.key) :
    GovernProof.Success (body x y pid n e.height s) ↔ n = 2 ∧ Ready e a b := by
  constructor
  · rintro ⟨post,op⟩
    obtain ⟨head,key,two,auth,fit,_⟩ := (pair q).mp op
    exact ⟨two,diff,head,key,auth,fit⟩
  · rintro ⟨two,_,head,key,auth,fit⟩
    obtain ⟨t,addr⟩ := (lookup q head).iff.mpr key
    exact ⟨_,(pair q).mpr ⟨head,key,two,auth,fit,t,addr,rfl⟩⟩

theorem writes (op : body x y pid n e.height s = .ok () u) :
    Written s u x y (a.funds+b.funds) := by
  obtain ⟨head,_,_,_,_,t,addr,rfl⟩ := (pair q).mp op
  exact OrderWrites.stores (region q head) ((lookup q head).frame t addr) _

end Program.OrderPair
