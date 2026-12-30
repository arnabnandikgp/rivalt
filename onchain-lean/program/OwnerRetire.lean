import OwnerPair
import StoreImage

/-! Refinement of the two-account retirement path, including an already
inactive margin, outstanding obligations and an exhausted revision. -/
namespace Program.OwnerRetire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire
open OwnerEntry OwnerPair OwnerEvents OwnerErrors

abbrev closeTag : Bytes := [235,101,189,179,81,132,201,101]

def Matches (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (r : Runtime)
    (now : RiskWire.Clock) (o m : Raw) (data : Bytes) (step : SvmStep Unit) : Prop :=
  let host := OwnerContract.receipt r now data [o,m]
  observed step = traceOf s ∧
  reason step = OwnerFault.first (OwnerFault.checks r now data [o,m]) ∧
  match step with
  | .err _ _ => host = (false,[o,m],[]) ∧ OwnerReceipt.visible s step = s
  | .ok _ post => ∃ out, host = (true,[o,out],[]) ∧
      OwnerOutput.Effects s post (parent p xs) out ∧
      OwnerBook.Preserved [o,m] [o,out]

theorem failure {s t : SvmState} {p code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw} {data : Bytes} {now : RiskWire.Clock}
    (silent : traceOf t = traceOf s)
    (err : OwnerFault.first (OwnerFault.checks r now data [o,m]) = some (.custom code.toNat)) :
    Matches s p xs r now o m data (.err code t) :=
  ⟨silent,err.symm,OwnerFault.rollback _ _ _ _ _ err,rfl⟩

theorem success {s t post : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m out : Raw} {data : Bytes} {now : RiskWire.Clock}
    (keep : ∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → t.mem x = s.mem x)
    (silent : traceOf t = traceOf s)
    (write : StoreImage.Updated t post (parent p xs) out.data)
    (size : out.data.length = 1698)
    (ok : Membership.dispatch r now data [o,m] = some ([o,out],[])) :
    Matches s p xs r now o m data (.ok () post) := by
  have valid := (OwnerFault.valid _ _ _ _).mpr (by rw [ok]; rfl)
  have preserved := OwnerBook.conserved (by intro a b c h; cases h) ok
  refine ⟨write.quiet.trans silent,valid.symm,out,?_,⟨write.data,?_⟩,preserved⟩
  · rw [OwnerContract.receipt,ok]; rfl
  · intro x above no
    exact (write.frame x (by rw [size]; exact no)).trans (keep x above)

def allowed (m : Raw) :=
  byte m 79 == 0 && Venue.Owner.clear m && word m 83 == 0 && read m.data 99 2 == 0

def closed (m : Raw) (rev : UInt64) : Raw :=
  {m with data := put (write64 m.data 101 rev) 82 [1]}

theorem result {s : SvmState} {p : Ptr} {m : Raw}
    (im : OwnerImage.BytesAt s p m.data) (size : m.data.length = 1698)
    (bound : read m.data 150 4 ≤ 16) :
    retire p s = if allowed m then
      match Transfer.next (word m 101) with
      | none => .err 6010 s
      | some seq => .ok () ((s.writeU64 (p+101) seq).writeU8 (p+82) 1)
    else .err 6012 s := by
  have clear := OwnerProof.clearMarginOutcome (OwnerRead.margin im size bound)
  have kind : s.readU8 (p+79) = byte m 79 := AccountImage.asByte im 79 (by omega)
  have cash : s.readU64 (p+83) = word m 83 := OwnerRead.wordAt im 83 (by omega)
  have rev : s.readU64 (p+101) = word m 101 := OwnerRead.wordAt im 101 (by omega)
  have children : (s.readU16 (p+99) = 0) ↔ read m.data 99 2 = 0 := by
    have r : (s.readU16 (p+99)).toNat = read m.data 99 2 := OwnerRead.read16 im 99 (by omega)
    rw [← UInt16.toNat_inj,r]; rfl
  unfold retire allowed
  simp only [Bind.bind,SolanaM.bind,clear]
  cases hc : Venue.Owner.clear m
  · simp
  simp only [ite_true,loadU8,rawLoadU8,loadU64,rawLoadU64,loadU16,rawLoadU16,
    kind,cash,SolanaM.require,Bool.and_eq_true,beq_iff_eq,children,and_true]
  by_cases h : (byte m 79 = 0 ∧ word m 83 = 0) ∧ read m.data 99 2 = 0
  · rw [ite_eq_left h,ite_eq_left h]
    simp only [SolanaM.pure,OwnerProof.bumpStep,rev]
    cases Transfer.next (word m 101) <;> rfl
  rw [ite_eq_right h,ite_eq_right h]
  rfl

theorem trace (r : Runtime) (now : RiskWire.Clock) (o m : Raw) :
    OwnerFault.first (OwnerFault.checks r now closeTag [o,m]) =
      if Venue.Owner.margin r o m then
        if allowed m then
          if (Transfer.next (word m 101)).isSome then none else some (.custom 6010)
        else some (.custom 6012)
      else some (.custom 6005) := by
  simp [OwnerFault.checks,closeTag,OwnerFault.retire,OwnerFault.first,allowed,OwnerFault.revision]

theorem write {t : SvmState} {p : Ptr} {m : Raw}
    (im : OwnerImage.BytesAt t p m.data) (size : m.data.length = 1698) (seq : UInt64) :
    let post := (t.writeU64 (p+101) seq).writeU8 (p+82) 1
    StoreImage.Updated t post p (closed m seq).data ∧ (closed m seq).data.length = 1698 := by
  have rev := StoreImage.word im 101 seq (by omega)
  have len : (write64 m.data 101 seq).length = 1698 :=
    (length64 _ _ _ (by omega)).trans size
  have flag := StoreImage.byte rev.data 82 1 (by omega)
  have same := (overwrite (write64 m.data 101 seq) [1] 82 (by rw [len]; decide)).1
  exact ⟨StoreImage.compose rev flag same.symm,same.trans len⟩

theorem preparedResult {s t : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw} (ready : Ready s t p xs m closeTag)
    (ms : m.data.length = 1698) (init : Initialized r o m) (now : RiskWire.Clock) :
    Matches s p xs r now o m closeTag
      (if Venue.Owner.margin r o m then select (parent p xs) (message p xs) 8 t
       else .err 6005 t) := by
  have tag : t.readU64 (message p xs) = 0x65c98451b3bd65eb :=
    (AccountImage.tagEq ready.ix (by decide) _).mpr (by decide)
  rw [closeStep _ _ _ tag]
  have first := trace r now o m
  cases active : Venue.Owner.margin r o m
  · apply failure ready.trace
    rw [first,active]; rfl
  rw [ite_eq_left rfl,result ready.margin ms init.count]
  cases ok : allowed m
  · apply failure ready.trace
    rw [first,active,ok]; rfl
  rw [ite_eq_left rfl]
  cases seq : Transfer.next (word m 101) with
  | none =>
    apply failure ready.trace
    rw [first,active,ok,seq]; rfl
  | some next =>
    have permitted : Venue.Owner.closeMargin m = some (closed m next) := by
      unfold allowed at ok
      simp [Venue.Owner.closeMargin,ok,seq,closed,guard]
    obtain ⟨writes,size⟩ := write ready.margin ms next
    apply success (out := closed m next) ready.above.keep ready.trace writes size
    simp [Membership.dispatch,Venue.Owner.dispatch,active,permitted,closeTag,guard]

theorem agrees {s : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw}
    (link : Linked s p xs r o m 8 closeTag) (init : Initialized r o m) (now : RiskWire.Clock) :
    Matches s p xs r now o m closeTag (Owner.entry p s) := by
  obtain ⟨t,ready,step⟩ := prepared link init
  rw [step]
  exact preparedResult ready link.size init now

end Program.OwnerRetire
