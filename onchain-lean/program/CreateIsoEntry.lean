import CreateIsoWrite

namespace Program.CreateIsoEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateBank CreateSingle CreateIso

/-! Commit both records or expose the original state. The child
count and parent revision must each admit an exact increment. -/

abbrev Open (s w : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (b : UInt8) :=
  Opened s (args s (marginPtr i xs) (marketPtr i xs) (message i xs)) w
    (payer i xs) (dst i xs) (system i xs) (program i xs) (buf s) 4 157 b

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (o a m p y : Raw) (sub : UInt16) : Prop where
  serialized : ValidSerializedInput s i xs 10
  count : xs.length = 5
  bytes : OwnerImage.BytesAt s (message i xs) (ix sub)
  mapping : Mapping s (args s (marginPtr i xs) (marketPtr i xs) (message i xs))
    (payer i xs) (dst i xs) (system i xs) (program i xs) (buf s) 4 157 e o p y (seeds a m sub)
  kept : ∀ w b, Open s w i xs b →
    CreateIsoWrite.Readback w (payer i xs) (marginPtr i xs) (marketPtr i xs) (dst i xs)
      (program i xs) (message i xs) e o a m sub

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {o a m p y : Raw} {sub : UInt16}

theorem parsed (link : Linked s i xs e o a m p y sub) (post : SvmState) :
    Create.entry i s = .ok () post ↔
      ∃ b w, Open s w i xs b ∧
        complete (payer i xs) (marginPtr i xs) (marketPtr i xs) (dst i xs)
          (program i xs) (message i xs) b w = .ok () post := by
  have head : s.readU64 (message i xs) = 0x946ec909e75b83c8 :=
    (AccountImage.tagEq link.bytes (by simp [ix,tag]) _).mpr rfl
  rw [route link.serialized link.count head]
  exact run link.mapping.input _ _ _ post

def Allowed (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (o a m p y : Raw) (sub : UInt16) :=
  cost s 157 ≤ funds s (payer i xs) ∧
    ∃ par out, Creation.dispatch e (ix sub) [o,a,m,p,y] = some [o,par,m,out,y]

def Effects (s post : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (o a m p y : Raw) (sub : UInt16) : Prop :=
  cost s 157 ≤ funds s (payer i xs) ∧
  funds post (payer i xs) = funds s (payer i xs) - cost s 157 ∧
  funds post (dst i xs) = cost s 157 ∧
  funds post (payer i xs) + funds post (dst i xs) = funds s (payer i xs) ∧
  ∃ w par out, ∃ rev : UInt64, Creation.dispatch e (ix sub) [o,a,m,p,y] = some [o,par,m,out,y] ∧
    Wire.read a.data 99 2 + 1 < 65536 ∧ rev.toNat = (word a 101).toNat+1 ∧
    par = CreateIsoParent.parent a rev ∧
    Allocated w (payer i xs) (dst i xs) (program i xs) 157 o.account.key e.runtime.clearing
      (funds s (payer i xs)) (cost s 157) ∧
    CreateIsoWrite.Saved w post (payer i xs) (marginPtr i xs) (dst i xs) par out

theorem signed {o y : Raw} (ready : Creation.payer o y) : o.signer := by
  simp only [Creation.payer,Bool.and_eq_true] at ready
  exact ready.1.1.1

theorem committed (link : Linked s i xs e o a m p y sub) {post : SvmState}
    (ok : Create.entry i s = .ok () post) : Effects s post i xs e o a m p y sub := by
  obtain ⟨b,w,op,last⟩ := (parsed link post).mp ok
  obtain ⟨⟨ready,addr,paid⟩,alloc⟩ := allocation link.mapping op
  obtain ⟨rev,good,saved⟩ := CreateIsoWrite.committed (link.kept w b op)
    (signed ready.1) alloc.zero p last
  have debit := saved.1.trans alloc.debit
  have credit := saved.2.1.trans alloc.credit
  refine ⟨paid,debit,credit,?_,w,CreateIsoParent.parent a rev,initialized e a m p sub b,rev,
    ?_,good.2.1,Transfer.next_iff.mp good.2.2,rfl,alloc,saved⟩
  · rw [debit,credit]
    exact Nat.sub_add_cancel paid
  · exact (host ..).mpr ⟨ready,b,rev,addr,good,rfl,rfl⟩

theorem accepted (link : Linked s i xs e o a m p y sub) :
    (∃ post, Create.entry i s = .ok () post) ↔ Allowed s i xs e o a m p y sub := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨paid,_,_,_,_,par,out,_,h,_⟩ := committed link ok
    exact ⟨paid,par,out,h⟩
  · rintro ⟨paid,par,out,h⟩
    obtain ⟨ready,b,rev,addr,good,_⟩ := (host ..).mp h
    obtain ⟨w,op⟩ := (admissible link.mapping).mpr ⟨ready,addr,paid⟩
    have alloc := (allocation link.mapping op).2
    obtain ⟨post,last⟩ := CreateIsoWrite.accepted (link.kept w b op) (signed ready.1) alloc.zero p b good
    exact ⟨post,(parsed link post).mpr ⟨b,w,op,last⟩⟩

def Receipt (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (o a m p y : Raw) (sub : UInt16) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s i xs e o a m p y sub ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post i xs e o a m p y sub

theorem receipt (link : Linked s i xs e o a m p y sub) :
    Receipt s i xs e o a m p y sub (Create.entry i s) := by
  cases step : Create.entry i s with
  | ok v post => cases v;exact committed link step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link).mpr h
    rw [step] at ok
    contradiction

end Program.CreateIsoEntry
