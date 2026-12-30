import ObserveFundHost

namespace Program.ObserveFundBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage CreateBank ObserveFundRecord

structure Slots where
  g : Ptr
  p : Ptr
  d : Ptr
  m : Ptr
  st : Ptr
  a : Ptr
  f : Ptr
  acc : Ptr
  sys : Ptr
  pid : Ptr
  msg : Ptr

abbrev fund (x : Slots) := Observe.createFund x.g x.m x.f x.sys x.pid false
abbrev accumulator (x : Slots) := Observe.createFund x.g x.m x.acc x.sys x.pid true
def costBoth (s : SvmState) := cost s 283 + cost s 150
def Both (s u : SvmState) (x : Slots) :=
  ∃ t, fund x s = .ok () t ∧ accumulator x t = .ok () u

structure Context (s : SvmState) (x : Slots) (e : Env) (o m f acc y : Raw) : Prop where
  first : ObserveFundRecord.Context s x.g x.m x.f x.sys x.pid e o m f y false
  second : ∀ t, fund x s = .ok () t →
    ObserveFundRecord.Context t x.g x.m x.acc x.sys x.pid e o m acc y true
  keeps : ∀ t w k, fund x s = .ok () t → Open t w x.g x.m x.acc x.sys x.pid true k →
    (∀ xs, BytesAt t (AccountView.dataPtr x.f) xs → xs.length = 283 →
      BytesAt w (AccountView.dataPtr x.f) xs) ∧ funds w x.f = funds t x.f
  order : (AccountView.dataPtr x.f).toNat+283 ≤ (AccountView.dataPtr x.acc).toNat
  coins : (x.f+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.acc).toNat

def Budget (s : SvmState) (x : Slots) (e : Env) (o m f acc y : Raw) (b k : UInt8) :=
  costBoth s ≤ funds s x.g ∧
  CreateFresh.Ready o f y 0 ∧ e.derive (seeds m false) = some (f.account.key,b) ∧
  CreateFresh.Ready o acc y 0 ∧ e.derive (seeds m true) = some (acc.account.key,k)

structure Paid (s u : SvmState) (x : Slots) (e : Env) (o m f acc y : Raw) (b k : UInt8) : Prop where
  allowed : Budget s x e o m f acc y b k
  debit : funds u x.g = funds s x.g - costBoth s
  left : funds u x.f = cost s 283
  right : funds u x.acc = cost s 150
  conserved : funds u x.g + funds u x.f + funds u x.acc = funds s x.g
  terms : BytesAt u (AccountView.dataPtr x.f) (record m b false)
  state : BytesAt u (AccountView.dataPtr x.acc) (record m k true)
  ordered : ∃ t, Created s t x.g x.f x.pid e o m f y false b ∧
    Created t u x.g x.acc x.pid e o m acc y true k

variable {s u : SvmState} {x : Slots} {e : Env} {o m f acc y : Raw}

theorem paid (h : Context s x e o m f acc y) (calls : Both s u x) :
    ∃ b k, Paid s u x e o m f acc y b k := by
  obtain ⟨t,one,two⟩ := calls
  obtain ⟨b,first⟩ := created h.first one
  have context := h.second t one
  obtain ⟨k,w,op,last⟩ := (run context u).mp two
  obtain ⟨z,step,second⟩ := build context op
  rw [step] at last
  cases last
  obtain ⟨_,_,im⟩ := first.written
  have len : (record m b false).length = 283 := size ..
  obtain ⟨kept,coin⟩ := h.keeps t w k one op
  obtain ⟨_,alloc⟩ := CreateSingle.allocation context.mapping op
  obtain ⟨v,save,out,_⟩ := written (m := m) alloc.zero (context.key w k op) context.sep k
  rw [step] at save
  cases save
  have image := CreateStore.preserved out (kept _ im.data len) (.inr (by rw [len];exact h.order))
  have left := (CreateSettle.unchanged out _ h.coins).trans (coin.trans first.credit)
  have fee : cost t (space true) = cost s 150 := by rw [cost,first.rent];rfl
  have right := second.credit.trans fee
  have debit : funds t x.g = funds s x.g - cost s 283 := first.debit
  have rest := second.debit
  rw [fee,debit,Nat.sub_sub] at rest
  obtain ⟨r1,key1,ok1⟩ := first.allowed
  obtain ⟨r2,key2,ok2⟩ := second.allowed
  rw [fee,debit] at ok2
  change cost s 283 ≤ _ at ok1
  change funds _ x.f = cost s 283 at left
  refine ⟨b,k,⟨by unfold costBoth;omega,r1,key1,r2,key2⟩,rest,left,right,?_,image,out.data,
    t,first,second⟩
  rw [rest,left,right]
  omega

theorem funded (h : Context s x e o m f acc y) {b k : UInt8}
    (ok : Budget s x e o m f acc y b k) :
    ∃ u, Both s u x := by
  obtain ⟨budget,r1,key1,r2,key2⟩ := ok
  unfold costBoth at budget
  obtain ⟨t,one,first⟩ := ObserveFundRecord.funded (b := b) h.first
    ⟨r1,key1,by change cost s 283 ≤ _;omega⟩
  have fee : cost t (space true) = cost s 150 := by rw [cost,first.rent];rfl
  have debit : funds t x.g = funds s x.g - cost s 283 := first.debit
  obtain ⟨u,two,_⟩ := ObserveFundRecord.funded (b := k) (h.second t one)
    ⟨r2,key2,by rw [fee,debit];omega⟩
  exact ⟨u,t,one,two⟩

end Program.ObserveFundBank
