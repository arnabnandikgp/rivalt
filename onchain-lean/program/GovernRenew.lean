import GovernAccess

namespace Program.GovernRenew
variable {full : LeanSVM.Ptr}
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput
open GovernRoute GovernAccess
open OwnerPair (message program)

/-! The renewal timestamp is signed, but the image stores its original
eight bytes. A zero expiry revokes without invoking the clock. -/

def expiry (ix : Bytes) := RiskWire.signed ix 8 8

def updated (a : Raw) (v : Int) : Raw :=
  {a with data := put a.data 79 (encode 8 (v % 2^64).toNat ++ [if v == 0 then 0 else 1])}

theorem bits (v : UInt64) :
    (v.toBitVec.toInt % 2^64).toNat = v.toNat ∧ (v.toBitVec.toInt = 0 ↔ v = 0) := by
  rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,← UInt64.toNat_inj,UInt64.toNat_zero]
  have := v.toNat_lt
  split <;> omega

theorem written {s : SvmState} {p : Ptr} {a : Raw}
    (im : BytesAt s p a.data) (size : a.data.length = 88) (v : UInt64) :
    StoreImage.Updated s ((s.writeU64 (p+79) v).writeU8 (p+87) (if v = 0 then 0 else 1)) p
      (updated a v.toBitVec.toInt).data := by
  have exp := StoreImage.word im 79 v (by omega)
  have len := length64 a.data 79 v (by omega)
  let flag : UInt8 := if v = 0 then 0 else 1
  have bit := StoreImage.byte exp.data 87 flag (by omega)
  have fit : 87 + [flag].length ≤ (write64 a.data 79 v).length := by simp [len,size]
  have join := GovernEdit.adjacent a.data (encode 8 v.toNat) [flag] 79 (by simp [width,size])
  rw [width] at join
  have out := StoreImage.compose exp bit (overwrite _ _ _ fit).1.symm
  simp only [updated,(bits v).1,beq_iff_eq,(bits v).2]
  rw [← join]
  exact out

theorem clock {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d a : Raw} {ix : Bytes} {u : SvmState}
    (link : Linked s i xs full e g p d a ix) (f : Frame s u 296) :
    getClock (OwnerClock.buffer u) {u with stackSp := OwnerClock.buffer u} = .ok 0 (OwnerClock.stamp u) ∧
    Frame s (OwnerClock.stamp u) 336 ∧
    ((OwnerClock.stamp u).readU64 (OwnerClock.buffer u+32)).toBitVec.toInt = e.clock.time := by
  have level := f.level
  have room := link.room
  have align := link.aligned
  have below := link.below
  have := s.stackSp.toNat_lt
  let outer := {s with stackSp := u.stackSp+104}
  have off : outer.stackSp.toNat = u.stackSp.toNat+104 :=
    u64_add_ofNat_toNat_noWrap (k := 104) (by omega)
  have ok : OwnerClock.Aligned outer := ⟨by omega,by omega,by omega⟩
  obtain ⟨call,frame,silent,time⟩ := OwnerClock.timestamp ok off.symm
  have size : (OwnerClock.stamp u).stackSp.toNat+40 = u.stackSp.toNat := by
    rw [frame.sp,OwnerClock.buffer,u64_sub_toNat_noWrap (by change 40 ≤ _;omega),
      show (40:Ptr).toNat = 40 by rfl]
    omega
  have same : u.unixTimestamp = s.unixTimestamp := congrArg Prod.fst f.trace
  exact ⟨call,compose f ⟨size,frame.keep,silent⟩,by rw [time,same,link.now]⟩

structure Effects (s u : SvmState) (p : Ptr) (out : Raw) : Prop where
  image : BytesAt u p out.data
  frame : ∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → ¬inSpanNat p out.data.length x → u.mem x = s.mem x
  quiet : traceOf u = traceOf s

theorem writes {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d a : Raw} {ix : Bytes} {u : SvmState} {used : Nat} (v : UInt64)
    (link : Linked s i xs full e g p d a ix) (f : Frame s u used) :
    let q := data i xs 3
    Effects s ((u.writeU64 (q+79) v).writeU8 (q+87) (if v = 0 then 0 else 1)) q
      (updated a v.toBitVec.toInt) := by
  have result := written (after link.account f).bytes link.size v
  exact ⟨result.data,fun x h no => (result.frame x no).trans (f.keep _ h),result.quiet.trans f.trace⟩

theorem change {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d a : Raw} {ix : Bytes} {u : SvmState}
    (link : Linked s i xs full e g p d a ix) (f : Frame s u 296) :
    let step := GovernRole.change (data i xs 3) (message i xs) u
    if expiry ix = 0 ∨ e.clock.time < expiry ix then
      ∃ post, step = .ok () post ∧ Effects s post (data i xs 3) (updated a (expiry ix))
    else ∃ t, step = .err 6001 t ∧ traceOf t = traceOf s := by
  let v := u.readU64 (message i xs+8)
  have input := keepInput link.input link.above (below f)
  have eq : v.toNat = read ix 8 8 := read64 input 8 (by rw [link.length];decide)
  have signed : expiry ix = v.toBitVec.toInt := (OwnerDelegate.signedRead eq).symm
  rw [signed]
  dsimp only
  by_cases revoke : v = 0
  · rw [ite_eq_left (Or.inl ((bits v).2.mpr revoke)),GovernRole.revoke _ _ _ revoke]
    have h := writes v link f
    rw [ite_eq_left revoke,revoke] at h
    rw [revoke]
    exact ⟨_,rfl,h⟩
  obtain ⟨call,stamped,time⟩ := clock link f
  have alloc : stackAlloc 40 u =
      .ok (OwnerClock.buffer u) {u with stackSp := OwnerClock.buffer u} := rfl
  rw [GovernRole.renew u _ _ (data i xs 3) (message i xs) _ revoke alloc call]
  dsimp only
  rw [time]
  have ne := mt (bits v).2.mp revoke
  by_cases future : e.clock.time < v.toBitVec.toInt
  · rw [ite_eq_left (Or.inr future),ite_eq_left future]
    have h := writes v link stamped
    rw [ite_eq_right revoke] at h
    exact ⟨_,rfl,h⟩
  rw [ite_eq_right (not_or_intro ne future),ite_eq_right future]
  exact ⟨_,rfl,stamped.trace⟩

theorem request {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d a : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d a ix) (z : GovernContract.Result) :
    GovernContract.Contract e ix [g,p,d,a] z ↔
      (GovernContract.Root e g p d ∧ Active e d a) ∧
      (expiry ix = 0 ∨ e.clock.time < expiry ix) ∧ z = ([g,p,d,updated a (expiry ix)],[]) := by
  simp only [GovernContract.Contract,GovernContract.RoleChange,link.tag,link.length,Active,
    seeds,expiry,updated,true_and,and_assoc]
  rfl

def Agrees (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (e : Env) (g p d a : Raw) (ix : Bytes) (step : SvmStep Unit) : Prop :=
  match step with
  | .err code t =>
      (¬ ∃ z, GovernContract.Contract e ix [g,p,d,a] z) ∧ OwnerReceipt.visible s step = s ∧
      (GovernContract.Root e g p d ∧ Active e d a → traceOf t = traceOf s ∧ code = 6001)
  | .ok _ post => ∃ out, GovernContract.Contract e ix [g,p,d,a] ([g,p,d,out],[]) ∧
      Effects s post (data i xs 3) out

theorem receipt {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d a : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d a ix) :
    Agrees s i xs e g p d a ix (Govern.entry i s) := by
  rw [route link]
  cases ok : admit i xs full s with
  | err code t =>
    have no : ¬ (GovernContract.Root e g p d ∧ Active e d a) := by
      intro auth
      obtain ⟨_,h⟩ := (decision link).iff.mpr auth
      rw [ok] at h
      contradiction
    exact ⟨fun ⟨z,h⟩ => no ((request link z).mp h).1,rfl,fun auth => False.elim (no auth)⟩
  | ok v u =>
    cases v
    have auth := (decision link).iff.mp ⟨_,ok⟩
    have result := change link ((decision link).frame _ ok)
    dsimp only at result ⊢
    by_cases valid : expiry ix = 0 ∨ e.clock.time < expiry ix
    · rw [ite_eq_left valid] at result
      obtain ⟨post,run,w⟩ := result
      rw [run]
      exact ⟨_,(request link _).mpr ⟨auth,valid,rfl⟩,w⟩
    rw [ite_eq_right valid] at result
    obtain ⟨t,err,quiet⟩ := result
    rw [err]
    exact ⟨fun ⟨z,h⟩ => valid ((request link z).mp h).2.1,rfl,fun _ => ⟨quiet,rfl⟩⟩

end Program.GovernRenew
