import BackstopRegisterDebit

namespace Program.BackstopRegisterPost
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open BackstopRegisterBudget (room change)
open BackstopRegisterDebit (shift)
open Creation (zeros)
open FundChunk (Chunk)
open LaneStartPosition (funded)

structure Input (s : SvmState) (q : Slots) (msg : Bytes) (f : Fixed) : Prop where
  b : BytesAt s (dataPtr q.b) f.b.raw.data
  src : BytesAt s (dataPtr q.src) f.src.raw.data
  pos : BytesAt s (dataPtr q.pos) (zeros 157)
  ix : BytesAt s q.ix msg
  bs : 76 ≤ f.b.raw.data.length
  ms : 162 ≤ f.src.raw.data.length
  wide : 44 ≤ msg.length
  left : (dataPtr q.b).toNat + f.b.raw.data.length ≤ (dataPtr q.src).toNat
  right : (dataPtr q.src).toNat + f.src.raw.data.length ≤ (dataPtr q.pos).toNat

structure Words (s : SvmState) (q : Slots) (msg : Bytes) : Prop where
  a : (s.readU64 (q.ix+12)).toNat = amount msg
  n : (s.readU64 (q.ix+20)).toNat = lots msg
  r : (s.readU64 (q.ix+28)).toNat = stress msg
  d : (s.readU64 (q.ix+36)).toNat = delay msg

def reserve (q : Slots) (s : SvmState) := BackstopRegister.reserve q.b q.src q.pos
  (s.readU64 (q.ix+12)) (s.readU64 (q.ix+20)) (s.readU64 (q.ix+28)) (s.readU64 (q.ix+36)) s

abbrev ok (s : SvmState) (q : Slots) (f : Fixed) :=
  let n := s.readU64 (q.ix+12)
  room f.b.raw (s.readU64 (q.ix+20)) ∧ LaneStartDebit.allowed f.src.raw n ∧
  LaneEndCounter.fits f.src.raw 101

theorem guard (h : Words s q msg) : BackstopRegister.terms
    (s.readU64 (q.ix+12)) (s.readU64 (q.ix+20)) (s.readU64 (q.ix+28)) (s.readU64 (q.ix+36))
    s = .ok () t ↔ terms msg ∧ t = s := by
  simp [BackstopRegister.terms,bind_ok_iff,require_ok_iff,
    UInt64.le_iff_toNat_le,UInt64.lt_iff_toNat_lt,h.a,h.n,h.r,h.d,terms,and_assoc]
  grind

theorem policy (h : Words s q msg) : terms msg ∧ ok s q f ↔ allowed msg f := by
  simp only [ok,room,LaneStartDebit.allowed,LaneEndCounter.fits,LaneEndCredit.limit,
    h.a,h.n,allowed,terms,cash,seq,assigned,ceiling,bseq]
  omega

def dest (f : Fixed) := { f.pos.raw with data := zeros 157 }

structure Effect (s t : SvmState) (q : Slots) (msg : Bytes) (f : Fixed) : Prop where
  b : BytesAt t (dataPtr q.b) (budget msg f)
  src : BytesAt t (dataPtr q.src) (debited msg f)
  pos : BytesAt t (dataPtr q.pos) (funded (amount msg))
  frame : ∀ j, ¬inSpanNat (dataPtr q.b) f.b.raw.data.length j →
    ¬inSpanNat (dataPtr q.src) f.src.raw.data.length j →
    ¬inSpanNat (dataPtr q.pos) 157 j → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

variable (h : Input s q msg f)
include h

theorem words : Words s q msg := by
  have wide := h.wide
  exact ⟨read64 h.ix 12 (by omega),read64 h.ix 20 (by omega),read64 h.ix 28 (by omega),
    read64 h.ix 36 (by omega)⟩

theorem beginShift (c : Chunk s t (dataPtr q.b) f.b.raw.data.length (budget msg f)) :
    OwnerDual.Both t t (dataPtr q.src) (dataPtr q.pos) f.src.raw.data (dest f).data := by
  have := h.left
  have := h.right
  exact OwnerDual.start (c.keep h.src (.inl h.left)) (c.keep h.pos (.inl (by omega))) h.right

theorem assign (fit : room f.b.raw (s.readU64 (q.ix+20))) :
    Chunk s (change s (dataPtr q.b) f.b.raw (s.readU64 (q.ix+20))) (dataPtr q.b)
      f.b.raw.data.length (budget msg f) := by
  have out := BackstopRegisterBudget.updated h.b h.bs fit
  unfold BackstopRegisterBudget.record at out
  rw [(words h).n] at out
  exact out

theorem path : reserve q s = .ok () t ↔
    terms msg ∧ room f.b.raw (s.readU64 (q.ix+20)) ∧
    shift (dataPtr q.src) (dataPtr q.pos) (s.readU64 (q.ix+12))
      (change s (dataPtr q.b) f.b.raw (s.readU64 (q.ix+20))) = .ok () t := by
  simp only [reserve,BackstopRegister.reserve,bind_ok_iff,OwnerContext.one,guard (words h),shift]
  constructor
  · rintro ⟨_,⟨test,rfl⟩,u,assigned,last⟩
    obtain ⟨fit,rfl⟩ := (BackstopRegisterBudget.admission h.b h.bs).mp assigned
    exact ⟨test,fit,last⟩
  · rintro ⟨test,fit,last⟩
    exact ⟨s,⟨test,rfl⟩,_,(BackstopRegisterBudget.admission h.b h.bs).mpr ⟨fit,rfl⟩,last⟩

theorem admitted : (∃ t, reserve q s = .ok () t) ↔ allowed msg f := by
  rw [←policy (words h)]
  constructor
  · rintro ⟨t,step⟩
    obtain ⟨test,fit,op⟩ := (path h).mp step
    exact ⟨test,fit,(BackstopRegisterDebit.paid (beginShift h (assign h fit)) h.ms rfl rfl).mp ⟨t,op⟩⟩
  · rintro ⟨test,fit,yes⟩
    obtain ⟨t,op⟩ := (BackstopRegisterDebit.paid (beginShift h (assign h fit)) h.ms rfl rfl).mpr yes
    exact ⟨t,(path h).mpr ⟨test,fit,op⟩⟩

theorem posted (step : reserve q s = .ok () t) : Effect s t q msg f := by
  obtain ⟨_,fit,op⟩ := (path h).mp step
  have c := assign h fit
  obtain ⟨both,level⟩ := BackstopRegisterDebit.output (beginShift h c) h.ms rfl rfl op
  unfold LaneStartDebit.debit LaneStartDebit.credit LaneEndWire.set at both
  simp only [(words h).a] at both
  have src := h.ms
  have ns : (debited msg f).length = f.src.raw.data.length := by
    unfold debited
    have first := (overwrite f.src.raw.data (encode 8 (cash f-amount msg)) 83 (by rw [width];omega)).1
    exact (overwrite _ _ _ (by rw [width,first];omega)).1.trans first
  have np := LaneStartPosition.size (amount msg)
  have frame : ∀ j, ¬inSpanNat (dataPtr q.src) f.src.raw.data.length j →
      ¬inSpanNat (dataPtr q.pos) 157 j →
      t.mem j = (change s (dataPtr q.b) f.b.raw (s.readU64 (q.ix+20))).mem j :=
    fun j a b => both.frame j (by rw [←ns] at a;exact a) (by rw [←np] at b;exact b)
  refine ⟨?_,both.left,both.right,fun j a b d => (frame j b d).trans (c.frame j a),
    level.trans c.level,both.quiet.trans c.write.quiet⟩
  apply BankFundMeta.keep c.write.data
  intro j ge lt
  have := h.left
  have := h.right
  rw [c.len] at lt
  exact frame j (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)

end Program.BackstopRegisterPost
