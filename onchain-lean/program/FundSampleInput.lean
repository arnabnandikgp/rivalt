import FundSampleClock

namespace Program.FundSampleInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck FundSampleAdmission FundSampleRoute FundSampleClock FundSampleWire

/-! The signature, role and report checks are outcomes. Inputs constrain
the representation, external responses, configuration and clock. -/
structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (p : Slots)
    (e : Env) (y : Rows) (ix : Bytes) (size : Ptr := 168) : Prop where
  serialized : ValidSerializedInput s i xs size
  count : xs.length = 8
  atSlots : slots i xs size = p
  head : ix.take 8 = tag
  len : ix.length = 168
  bytes : BytesAt s (OwnerPair.message i xs) ix
  msg : s.stackSp.toNat ≤ p.msg.toNat
  cfg : FundConfig.Valid y.f
  im : Images s p e y
  runtime : Runtime s e
  address : Responses s p e y
  role : ∀ t, FundSampleAdmission.admit p s = .ok () t → Answer t p e y
  keySep : (AccountView.keyPtr p.r).toNat+32 ≤ (AccountView.dataPtr p.x).toNat
  order : (AccountView.dataPtr p.m).toNat+83 ≤ (AccountView.dataPtr p.a).toNat
  riskSep : (AccountView.dataPtr p.a).toNat+243 ≤ (AccountView.dataPtr p.f).toNat
  fundSep : (AccountView.dataPtr p.f).toNat+283 ≤ (AccountView.dataPtr p.x).toNat
  endSep : (AccountView.dataPtr p.x).toNat+150 ≤ p.msg.toNat

variable {s t v : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {p : Slots}
    {e : Env} {y : Rows} {ix : Bytes} {size : Ptr} (h : Linked s i xs p e y ix size)

include h in
theorem admission : Spec s (FundSampleAdmission.admit p s) 464 (Allowed e y) :=
  FundSampleAdmission.checked h.im h.address (by have := h.runtime.room;omega)

include h in
theorem inputs (allowed : Allowed e y) (rd : Read s t e) (fr : Frame (stamped t) v 136) :
    FundSampleTransition.Inputs v p.r (AccountView.dataPtr p.m) (AccountView.dataPtr p.st)
      (AccountView.dataPtr p.a) (AccountView.dataPtr p.f) (AccountView.dataPtr p.x) p.msg (ptr t)
      y.r y.m y.st y.a y.f y.x ix e.clock ∧ FundSampleSpace.Frame s v := by
  obtain ⟨base,clk,top⟩ := preserved rd fr
  have level := base.level
  have space := h.runtime.room
  have f : FundSampleSpace.Frame s v := ⟨base.keep,by omega,base.trace⟩
  have z := h.im
  have msg : BytesAt s p.msg ix := by rw [← h.atSlots];exact h.bytes
  have data : FundSampleFrame.Data s p.r (AccountView.dataPtr p.m) (AccountView.dataPtr p.a)
      (AccountView.dataPtr p.f) (AccountView.dataPtr p.x) p.msg y.r y.m y.a y.f y.x ix :=
    ⟨⟨z.reporter.bytes,z.reporter.above⟩,⟨z.m.bytes,z.m.above⟩,⟨z.a.bytes,z.a.above⟩,
      ⟨z.f.bytes,z.f.above⟩,⟨z.x.bytes,z.x.above⟩,⟨msg,h.msg⟩,z.ms,z.asize,z.fs,z.xs,h.len⟩
  have ord := h.order
  have sep := h.riskSep
  have last := h.fundSep
  have pos := z.x.above
  have buf : (FundSampleSpace.buf v).toNat+80 = v.stackSp.toNat := by
    rw [FundSampleSpace.buf,u64_sub_toNat_noWrap (by change 80 ≤ _;omega),
      show (80:Ptr).toNat = 80 by rfl];omega
  exact ⟨⟨f.data data,(after z.st base).bytes,z.ss,FundAccounts.count allowed.2.2.2,
    ⟨h.keySep,by omega,by omega,last,h.endSep,by omega⟩,clk,top,rd.fit,by omega,h.runtime.positive⟩,f⟩

include h in
theorem executeAt (post : SvmState) :
    execute p s = .ok () post ↔ ∃ t, FundSampleAdmission.admit p s = .ok () t ∧
      ∃ v, signer p (ptr t) (stamped t) = .ok () v ∧ step p (ptr t) v = .ok () post := by
  rw [splitRun]
  apply exists_congr
  intro u
  apply and_congr_right
  intro ok
  exact stampedRun p post (FundSampleClock.read h.runtime ((admission h).frame u ok)).ok

theorem run (link : Linked s i xs p e y ix) (post : SvmState) :
    Fund.entry i s = .ok () post ↔ ∃ t, FundSampleAdmission.admit p s = .ok () t ∧
      ∃ v, signer p (ptr t) (stamped t) = .ok () v ∧ step p (ptr t) v = .ok () post := by
  rw [route link.serialized link.count link.len link.head link.bytes,link.atSlots]
  exact executeAt link post

end Program.FundSampleInput
