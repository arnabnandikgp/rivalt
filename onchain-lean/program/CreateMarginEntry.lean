import CreateMarginRead

namespace Program.CreateMarginEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateBank CreateSingle CreateMargin CreateMarginRead

/-! Allocation, domain readback and exact initialization for a signed
margin. Include the host's initial financial state in the commit. -/

abbrev Open (s w : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (b : UInt8) :=
  Opened s (args s (payer i xs) (message i xs)) w (payer i xs) (dst i xs) (system i xs)
    (program i xs) (buf s) 3 1698 b

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a dom p y : Raw) (id : UInt32) (mode : UInt8) : Prop where
  serialized : ValidSerializedInput s i xs 13
  count : xs.length = 4
  bytes : OwnerImage.BytesAt s (message i xs) (ix id mode)
  mapping : Mapping s (args s (payer i xs) (message i xs)) (payer i xs) (dst i xs) (system i xs)
    (program i xs) (buf s) 3 1698 e a p y (seeds a id)
  kept : ∀ w b, Open s w i xs b →
    Readback w (payer i xs) (domainPtr i xs) (dst i xs) (program i xs) (message i xs) e a dom id mode

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {a dom p y : Raw} {id : UInt32} {mode : UInt8}

theorem parsed (link : Linked s i xs e a dom p y id mode) (post : SvmState) :
    Create.entry i s = .ok () post ↔
      ∃ b w, Open s w i xs b ∧
        complete (payer i xs) (domainPtr i xs) (dst i xs) (program i xs) (message i xs) b w =
          .ok () post := by
  have head : s.readU64 (message i xs) = 0x4403c0a468489b13 :=
    (AccountImage.tagEq link.bytes (by simp [ix,tag]) _).mpr rfl
  rw [route link.serialized link.count head]
  exact run link.mapping.input _ _ post

def Allowed (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a dom p y : Raw) (id : UInt32) (mode : UInt8) :=
  cost s 1698 ≤ funds s (payer i xs) ∧
    ∃ out, Creation.dispatch e (ix id mode) [a,dom,p,y] = some [a,dom,out,y]

def Empty (out : Raw) : Prop :=
  out.data.length = 1698 ∧ word out 83 = 0 ∧ word out 91 = 0 ∧
    Wire.read out.data 99 2 = 0 ∧ word out 101 = 1 ∧ Wire.read out.data 150 4 = 0 ∧
    word out 154 = 0 ∧ byte out 82 = 0

def Effects (s post : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a dom p y : Raw) (id : UInt32) (mode : UInt8) :=
  cost s 1698 ≤ funds s (payer i xs) ∧
  funds post (payer i xs) = funds s (payer i xs) - cost s 1698 ∧
  funds post (dst i xs) = cost s 1698 ∧
  funds post (payer i xs) + funds post (dst i xs) = funds s (payer i xs) ∧
  ∃ w out, Creation.dispatch e (ix id mode) [a,dom,p,y] = some [a,dom,out,y] ∧
    Empty out ∧ Saved w post (payer i xs) (dst i xs) out.data ∧
    Allocated w (payer i xs) (dst i xs) (program i xs) 1698 a.account.key e.runtime.clearing
      (funds s (payer i xs)) (cost s 1698)

theorem committed (link : Linked s i xs e a dom p y id mode) {post : SvmState}
    (ok : Create.entry i s = .ok () post) :
    Effects s post i xs e a dom p y id mode := by
  obtain ⟨b,w,h,last⟩ := (parsed link post).mp ok
  obtain ⟨⟨ready,addr,paid⟩,alloc⟩ := allocation link.mapping h
  have done := finish (link.kept w b h) alloc b
  obtain ⟨valid,small⟩ := done.2 post last
  obtain ⟨t,step,changes⟩ := done.1 ⟨valid,small⟩
  rw [step] at last
  cases last
  have debit := changes.1.trans alloc.debit
  have credit := changes.2.1.trans alloc.credit
  obtain ⟨_,writable,owner,_,empty,exe⟩ := ready
  have init : Creation.margin e a dom p id mode = some (initialized e a dom p id mode b) :=
    Creation.newMargin.mpr ⟨small,owner,writable,exe,empty,b,addr,rfl⟩
  refine ⟨paid,debit,credit,?_,w,_,(host ..).mpr ⟨valid,?_,small,init⟩,Creation.zeroMargin init,
    changes,alloc⟩
  · rw [debit,credit]
    exact Nat.sub_add_cancel paid
  · exact (allocation link.mapping h).1.1

theorem accepted (link : Linked s i xs e a dom p y id mode) :
    (∃ post, Create.entry i s = .ok () post) ↔ Allowed s i xs e a dom p y id mode := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨paid,_,_,_,_,out,h,_⟩ := committed link ok
    exact ⟨paid,out,h⟩
  · rintro ⟨enough,out,h⟩
    obtain ⟨valid,ready,small,init⟩ := (host ..).mp h
    obtain ⟨_,_,_,_,_,b,addr,_⟩ := Creation.newMargin.mp init
    obtain ⟨w,opened⟩ := (admissible link.mapping (b := b)).mpr ⟨ready,addr,enough⟩
    have alloc := (allocation link.mapping opened).2
    obtain ⟨post,step,_⟩ := (finish (link.kept w b opened) alloc b).1 ⟨valid,small⟩
    exact ⟨post,(parsed link post).mpr ⟨b,w,opened,step⟩⟩

def Receipt (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env) (a dom p y : Raw)
    (id : UInt32) (mode : UInt8) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s i xs e a dom p y id mode ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post i xs e a dom p y id mode

theorem receipt (link : Linked s i xs e a dom p y id mode) :
    Receipt s i xs e a dom p y id mode (Create.entry i s) := by
  cases step : Create.entry i s with
  | ok v post => cases v;exact committed link step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link).mpr h
    rw [step] at ok
    contradiction

end Program.CreateMarginEntry
