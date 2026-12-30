import CreateSign
import CreateSettle

namespace Program.CreateSigning
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateBank CreateSingle CreateSign

/-! The same serialized instruction and bank mapping drive both
directions. The genesis value is unrestricted, including zero. -/

abbrev Open (t w : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (b : UInt8) :=
  Opened t (args t (domainPtr i xs)) w (payer i xs) (dst i xs) (system i xs)
    (program i xs) (buf t) 2 76 b

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (e : Env) (a c dom p y : Raw) (chain : Key) : Prop where
  serialized : ValidSerializedInput s i xs 40
  count : xs.length = 5
  bytes : OwnerImage.BytesAt s (message i xs) (ix chain)
  authority : GovernRoot.Linked s (payer i xs) (cfg i xs) (domainPtr i xs) (program i xs) e a c dom
  mapping : ∀ t, root i xs s = .ok () t →
    Mapping t (args t (domainPtr i xs)) (payer i xs) (dst i xs) (system i xs) (program i xs)
      (buf t) 2 76 e a p y (seeds dom)
  schedule : ∀ t, root i xs s = .ok () t → t.rent = s.rent
  payerWord : (payer i xs+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr (dst i xs)).toNat
  creditWord : (dst i xs+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr (dst i xs)).toNat
  above : s.stackSp.toNat ≤ (payer i xs+ABI.accLamportsOffset).toNat
  kept : ∀ t w b, root i xs s = .ok () t → Open t w i xs b →
    Readback w (domainPtr i xs) (dst i xs) (message i xs) dom.account.key chain

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {a c dom p y : Raw} {chain : Key}

theorem payerKept (link : Linked s i xs e a c dom p y chain)
    {t : SvmState} (ok : root i xs s = .ok () t) :
    funds t (payer i xs) = funds s (payer i xs) := by
  have frame := (GovernRoot.authority link.authority).frame _ ok
  let q := payer i xs+ABI.accLamportsOffset
  have above := link.above
  have room := link.payerWord
  have top := (AccountView.dataPtr (dst i xs)).toNat_lt
  have im : OwnerImage.BytesAt s q (encode 8 (s.readU64 q).toNat) := by
    refine ⟨?_,Output.word64 rfl⟩
    rw [width];unfold q;omega
  have kept := OwnerScratch.keepInput im above (GovernInput.below frame)
  have eq := (AccountImage.tagEq kept (by simp [width]) (s.readU64 q)).mpr
    (List.take_of_length_le (by simp [width]))
  exact congrArg UInt64.toNat eq

def Eligible (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a c dom p y : Raw) (b : UInt8) :=
  GovernContract.Root e a c dom ∧ Permitted s (payer i xs) 76 e a p y (seeds dom) b

theorem parsed (link : Linked s i xs e a c dom p y chain) (post : SvmState) :
    Create.entry i s = .ok () post ↔
      ∃ t b w, root i xs s = .ok () t ∧ Open t w i xs b ∧
        complete (domainPtr i xs) (dst i xs) (message i xs) b w = .ok () post := by
  have tagEq : s.readU64 (message i xs) = 0xd57e4b4233a2533e :=
    (AccountImage.tagEq link.bytes (by simp [ix,tag]) _).mpr rfl
  rw [route link.serialized link.count tagEq,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨t,auth,ok⟩
    obtain ⟨b,w,openOk,last⟩ := (run (link.mapping t auth).input (domainPtr i xs) (message i xs) post).mp ok
    exact ⟨t,b,w,auth,openOk,last⟩
  · rintro ⟨t,b,w,auth,openOk,last⟩
    exact ⟨t,auth,(run (link.mapping t auth).input _ _ _).mpr ⟨b,w,openOk,last⟩⟩

theorem admitted (link : Linked s i xs e a c dom p y chain) (b : UInt8) :
    (∃ t w, root i xs s = .ok () t ∧ Open t w i xs b) ↔ Eligible s i xs e a c dom p y b := by
  have guard := (GovernRoot.authority link.authority).iff
  constructor
  · rintro ⟨t,w,auth,h⟩
    have enable := (allocation (link.mapping t auth) h).1
    unfold Permitted cost at enable
    rw [payerKept link auth,link.schedule t auth] at enable
    exact ⟨guard.mp ⟨t,auth⟩,enable⟩
  · rintro ⟨perm,enable⟩
    obtain ⟨t,auth⟩ := guard.mpr perm
    refine ⟨t,?_⟩
    have need : Permitted t (payer i xs) 76 e a p y (seeds dom) b := by
      unfold Permitted cost
      rw [payerKept link auth,link.schedule t auth]
      exact enable
    obtain ⟨w,ok⟩ := (admissible (link.mapping t auth)).mpr need
    exact ⟨w,auth,ok⟩

def Allowed (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a c dom p y : Raw) (chain : Key) :=
  cost s 76 ≤ funds s (payer i xs) ∧
    ∃ out, Creation.dispatch e (ix chain) [a,c,dom,p,y] = some [a,c,dom,out,y]

def Effects (s post : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a c dom p y : Raw) (chain : Key) : Prop :=
  cost s 76 ≤ funds s (payer i xs) ∧
  funds post (payer i xs) = funds s (payer i xs) - cost s 76 ∧
  funds post (dst i xs) = cost s 76 ∧
  funds post (payer i xs) + funds post (dst i xs) = funds s (payer i xs) ∧
  ∃ w out, Creation.dispatch e (ix chain) [a,c,dom,p,y] = some [a,c,dom,out,y] ∧
    Allocated w (payer i xs) (dst i xs) (program i xs) 76 a.account.key e.runtime.clearing
      (funds s (payer i xs)) (cost s 76) ∧
    StoreImage.Updated w post (AccountView.dataPtr (dst i xs)) out.data

theorem committed (link : Linked s i xs e a c dom p y chain) {post : SvmState}
    (ok : Create.entry i s = .ok () post) :
    Effects s post i xs e a c dom p y chain := by
  obtain ⟨t,b,w,auth,h,last⟩ := (parsed link post).mp ok
  obtain ⟨valid,ready,addr,enough⟩ := (admitted link b).mp ⟨t,w,auth,h⟩
  have alloc := (allocation (link.mapping t auth) h).2
  unfold cost at alloc
  rw [payerKept link auth,link.schedule t auth] at alloc
  have done := finish (link.kept t w b auth h) alloc.zero b
  have nonzero : chain ≠ 0 := by
    intro no
    rw [done.1 no] at last
    contradiction
  obtain ⟨u,step,write⟩ := done.2 nonzero
  rw [step] at last
  cases last
  have balance := CreateSettle.unchanged write _ link.payerWord
  have credit := CreateSettle.unchanged write _ link.creditWord
  rw [alloc.debit] at balance
  rw [alloc.credit] at credit
  refine ⟨enough,balance,credit,?_,w,initialized e dom p chain b,?_,alloc,write⟩
  · rw [balance,credit]
    exact Nat.sub_add_cancel enough
  · exact (host ..).mpr ⟨valid,ready,nonzero,b,addr,rfl⟩

theorem accepted (link : Linked s i xs e a c dom p y chain) :
    (∃ post, Create.entry i s = .ok () post) ↔ Allowed s i xs e a c dom p y chain := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨paid,_,_,_,_,out,h,_,_⟩ := committed link ok
    exact ⟨paid,out,h⟩
  · rintro ⟨enough,out,h⟩
    obtain ⟨valid,ready,nonzero,b,addr,_⟩ := (host ..).mp h
    obtain ⟨t,w,auth,opened⟩ := (admitted link b).mpr ⟨valid,ready,addr,enough⟩
    have alloc := (allocation (link.mapping t auth) opened).2
    obtain ⟨post,step,_⟩ := (finish (link.kept t w b auth opened) alloc.zero b).2 nonzero
    exact ⟨post,(parsed link post).mpr ⟨t,b,w,auth,opened,step⟩⟩

def Receipt (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env) (a c dom p y : Raw)
    (chain : Key) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s i xs e a c dom p y chain ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post i xs e a c dom p y chain

theorem receipt (link : Linked s i xs e a c dom p y chain) :
    Receipt s i xs e a c dom p y chain (Create.entry i s) := by
  cases step : Create.entry i s with
  | ok v post => cases v;exact committed link step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link).mpr h
    rw [step] at ok
    contradiction

end Program.CreateSigning
