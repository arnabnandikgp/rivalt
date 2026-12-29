import ActivateRoute

namespace Program.ActivateInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents ActivateAdmission ActivateRoute

/-! The instruction revision comes from the signed bytes. Preserve it
across every validation frame and derive the subsequent clock location. -/

def rev (ix : Bytes) := UInt64.ofNat (Wire.read ix 8 8)

def Host (e : Env) (ix : Bytes) (r : Rows) (x y : Raw) :=
  Activation.dispatch e ix (rows r r.st r.a) = some (rows r x y,[])

theorem host {ix : Bytes} (head : ix.take 8 = tag) (size : 16 ≤ ix.length) (e : Env)
    (r : Rows) (x y : Raw) : Host e ix r x y ↔ Allowed e r ∧
      Activation.activate e.clock r.st r.a (rev ix) = some (x,y) := by
  simp only [Allowed,Authorized,ObserveAccess.Authorized,← GovernContract.root_iff]
  simp [Host,rows,Activation.dispatch,head,tag,size,guard,Option.bind_eq_some_iff,Prod.exists,rev,and_assoc]
  grind

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (x : Slots)
    (e : Env) (r : Rows) (ix : Bytes) : Prop where
  serialized : ValidSerializedInput s i xs len
  wide : 16 ≤ len
  size : xs.length = 14
  eq : slots i xs len = x
  head : ix.take 8 = tag
  len : 16 ≤ ix.length
  bytes : BytesAt s (OwnerPair.message i xs) ix
  msg : s.stackSp.toNat ≤ x.msg.toNat
  keys : Unique s x ↔ [r.c0.account.key,r.c1.account.key,r.c2.account.key,r.c3.account.key].Nodup
  admission : Unique s x → View s x e r
  state : BytesAt s (AccountView.dataPtr x.st) r.st.data
  risk : BytesAt s (AccountView.dataPtr x.a) r.a.data
  ss : r.st.data.length = 51
  sz : r.a.data.length = 243
  above : s.stackSp.toNat ≤ (AccountView.dataPtr x.st).toNat
  sep : (AccountView.dataPtr x.st).toNat+51 ≤ (AccountView.dataPtr x.a).toNat
  room : 1312 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time

variable {s t : SvmState} {i len : Ptr} {xs : List SerializedAccSpec} {x : Slots}
    {e : Env} {r : Rows} {ix : Bytes}

theorem inputs (h : Linked s i xs len x e r ix) (fr : GovernInput.Frame s t 1272) :
    ActivateWrite.Context t (AccountView.dataPtr x.st) (AccountView.dataPtr x.a) r.st r.a e.clock ∧
      t.readU64 (x.msg+8) = rev ix := by
  have low := h.above
  have order := h.sep
  have room := h.room
  have lev := fr.level
  have bound := h.below
  have aligned := h.aligned
  have lim := s.stackSp.toNat_lt
  have trace := fr.trace
  simp only [traceOf,Prod.mk.injEq] at trace
  have ptr : (ObserveMarkRoute.ptr t).toNat+40 = t.stackSp.toNat := by
    rw [ObserveMarkRoute.ptr,u64_sub_toNat_noWrap (by change 40 ≤ _;omega),
      show (40:Ptr).toNat = 40 by rfl];omega
  have place : ObserveTime.Place (ObserveMarkRoute.ptr t) :=
    ⟨by rw [Ne,← UInt64.toNat_inj,UInt64.toNat_zero];omega,by omega,by omega,by omega⟩
  have f := GovernInput.below fr
  refine ⟨⟨⟨OwnerScratch.keepInput h.risk (by omega) f,h.sz,by omega,by omega,place,
    by rw [trace.2.1,h.slot],by rw [trace.1,h.now]⟩,OwnerScratch.keepInput h.state low f,
    h.ss,by omega,order⟩,?_⟩
  have msg : BytesAt s x.msg ix := by rw [← h.eq];exact h.bytes
  have data := OwnerScratch.keepInput msg h.msg f
  have rd : (t.readU64 (x.msg+8)).toNat = Wire.read ix 8 8 := read64 data 8 (by have := h.len;omega)
  rw [rev,← rd,UInt64.ofNat_toNat]

abbrev transition (x : Slots) (v : UInt64) :=
  Activate.transition (AccountView.dataPtr x.st) (AccountView.dataPtr x.a) v

theorem run (h : Linked s i xs len x e r ix) (post : SvmState) :
    Activate.entry i s = .ok () post ↔ Unique s x ∧ ∃ u,
      ActivateAdmission.check x s = .ok () u ∧ transition x (rev ix) u = .ok () post := by
  rw [route h.serialized h.wide h.size h.bytes h.len h.head,h.eq]
  apply and_congr_right
  intro clean
  rw [execute,bind_ok_iff,OwnerContext.one]
  apply exists_congr
  intro u
  apply and_congr_right
  intro pre
  have value := (inputs h ((ActivateAdmission.checked (h.admission clean)).frame _ pre)).2
  simp only [Bind.bind,SolanaM.bind,loadU64,rawLoadU64,value]

end Program.ActivateInput
