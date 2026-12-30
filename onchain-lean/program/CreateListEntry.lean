import CreateListWrite

namespace Program.CreateListEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateBank CreateListGate CreateListStore CreateListHost CreateListBank CreateListWrite CreateList

/-! The listing receipt carries both System allocations and the final
three data images. After the second allocation the first account must
still contain the original rent and a zeroed market buffer. -/

abbrev Open (t v w : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (mb sb : UInt8) :=
  First t v (payer i xs) (marketPtr i xs) (system i xs) (program i xs) (message i xs) mb ∧
  Second t v w (payer i xs) (statePtr i xs) (system i xs) (program i xs) sb

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (o c d a r y : Raw) (id : UInt32) (cross : UInt8) : Prop where
  serialized : ValidSerializedInput s i xs 13
  count : xs.length = 6
  bytes : OwnerImage.BytesAt s (message i xs) (ix id cross)
  authority : GovernRoot.Linked s (payer i xs) (cfg i xs) (domainPtr i xs) (program i xs) e o c d
  above : s.stackSp.toNat ≤ (payer i xs+ABI.accLamportsOffset).toNat
  room : (payer i xs+ABI.accLamportsOffset).toNat+8 ≤ 2^64
  schedule : ∀ t, root i xs s = .ok () t → t.rent = s.rent
  mapping : ∀ t, root i xs s = .ok () t →
    Context t (payer i xs) (marketPtr i xs) (statePtr i xs) (system i xs) (program i xs)
      (message i xs) e o a r y id
  kept : ∀ t v w mb sb, root i xs s = .ok () t → Open t v w i xs mb sb →
    funds w (marketPtr i xs) = funds v (marketPtr i xs) ∧
    Readback w (payer i xs) (domainPtr i xs) (marketPtr i xs) (statePtr i xs) (message i xs)
      d a id cross

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {o c d a r y : Raw} {id : UInt32} {cross : UInt8}

theorem parsed (link : Linked s i xs e o c d a r y id cross) (post : SvmState) :
    Create.entry i s = .ok () post ↔
      ∃ t, root i xs s = .ok () t ∧ d.account.writable ∧
        ∃ mb v sb w, Open t v w i xs mb sb ∧
          complete (domainPtr i xs) (marketPtr i xs) (statePtr i xs) (message i xs) mb sb w =
            .ok () post := by
  have head : s.readU64 (message i xs) = 0x204371be35035da1 :=
    (AccountImage.tagEq link.bytes (by simp [ix,tag]) _).mpr rfl
  rw [route link.serialized link.count head,bind_ok_iff,OwnerContext.one]
  have next (t : SvmState) (ok : root i xs s = .ok () t) :=
    run (link.mapping t ok) (GovernInput.after link.authority.domainImage
      ((GovernRoot.authority link.authority).frame t ok)).writable post
  constructor
  · rintro ⟨t,auth,ok⟩
    obtain ⟨wr,mb,v,sb,w,one,two,last⟩ := (next t auth).mp ok
    exact ⟨t,auth,wr,mb,v,sb,w,⟨one,two⟩,last⟩
  · rintro ⟨t,auth,wr,mb,v,sb,w,⟨one,two⟩,last⟩
    exact ⟨t,auth,(next t auth).mpr ⟨wr,mb,v,sb,w,one,two,last⟩⟩

theorem payerKept (link : Linked s i xs e o c d a r y id cross)
    {t : SvmState} (ok : root i xs s = .ok () t) :
    funds t (payer i xs) = funds s (payer i xs) :=
  CreateGrantClock.balance (GovernInput.below ((GovernRoot.authority link.authority).frame _ ok))
    link.above link.room

def Allowed (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (o c d a r y : Raw) (id : UInt32) (cross : UInt8) :=
  costBoth s ≤ funds s (payer i xs) ∧
    ∃ dom out state, Creation.dispatch e (ix id cross) [o,c,d,a,r,y] = some [o,c,dom,out,state,y]

def Effects (s post : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (o c d a r y : Raw) (id : UInt32) (cross : UInt8) : Prop :=
  costBoth s ≤ funds s (payer i xs) ∧
  funds post (payer i xs) = funds s (payer i xs) - costBoth s ∧
  funds post (marketPtr i xs) = cost s 83 ∧ funds post (statePtr i xs) = cost s 51 ∧
  funds post (payer i xs) + funds post (marketPtr i xs) + funds post (statePtr i xs) =
    funds s (payer i xs) ∧
  ∃ v w dom out state,
    Creation.dispatch e (ix id cross) [o,c,d,a,r,y] = some [o,c,dom,out,state,y] ∧
    Wire.read dom.data 78 4 = id.toNat+1 ∧
    Allocated v (payer i xs) (marketPtr i xs) (program i xs) 83 o.account.key e.runtime.clearing
      (funds s (payer i xs)) (cost s 83) ∧
    Allocated w (payer i xs) (statePtr i xs) (program i xs) 51 o.account.key e.runtime.clearing
      (funds v (payer i xs)) (cost s 51) ∧
    Saved w post (payer i xs) (domainPtr i xs) (marketPtr i xs) (statePtr i xs)
      dom.data out.data state.data

theorem committed (link : Linked s i xs e o c d a r y id cross) {post : SvmState}
    (ok : Create.entry i s = .ok () post) : Effects s post i xs e o c d a r y id cross := by
  obtain ⟨t,auth,wr,mb,v,sb,w,op,last⟩ := (parsed link post).mp ok
  have admin := (GovernRoot.authority link.authority).iff.mp ⟨t,auth⟩
  obtain ⟨⟨ra,rr,ma,rs,can⟩,first,second,debit⟩ := paid (link.mapping t auth) op.1 op.2
  have schedule (n : Ptr) : cost t n = cost s n := by unfold cost;rw [link.schedule t auth]
  have total : costBoth t = costBoth s := by unfold costBoth;rw [schedule,schedule]
  rw [total,payerKept link auth] at can debit
  rw [payerKept link auth,schedule] at first
  rw [schedule] at second
  obtain ⟨same,h⟩ := link.kept t v w mb sb auth op
  obtain ⟨invalid,full,done⟩ := finish h second.zero mb sb
  have good : valid d id cross := by
    apply Classical.byContradiction
    intro bad
    rw [invalid bad] at last
    contradiction
  have fit : id.toNat+1 < 2^32 := by
    apply Classical.byContradiction
    intro bad
    rw [full good bad] at last
    contradiction
  obtain ⟨z,step,saved⟩ := done good fit
  rw [step] at last
  cases last
  have g := saved.payer.trans debit
  have m := saved.first.trans (same.trans first.credit)
  have st := saved.second.trans second.credit
  refine ⟨can,g,m,st,?_,v,w,change d id,initialized e a (marketData d.account.key id cross mb),
    initialized e r (stateData a.account.key sb),?_,
    (CreateListGate.written h.domain h.size fit).2.2,first,second,saved⟩
  · rw [g,m,st,Nat.add_assoc]
    exact Nat.sub_add_cancel can
  · exact (host ..).mpr ⟨admin,wr,ra,rr,good,fit,rfl,mb,sb,ma,rs,rfl,rfl⟩

theorem accepted (link : Linked s i xs e o c d a r y id cross) :
    (∃ post, Create.entry i s = .ok () post) ↔ Allowed s i xs e o c d a r y id cross := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨can,_,_,_,_,_,_,dom,out,state,call,_⟩ := committed link ok
    exact ⟨can,dom,out,state,call⟩
  · rintro ⟨can,dom,out,state,call⟩
    obtain ⟨admin,wr,ra,rr,good,fit,_,mb,sb,ma,rs,_⟩ := (host ..).mp call
    obtain ⟨t,auth⟩ := (GovernRoot.authority link.authority).iff.mpr admin
    have budget : costBoth t ≤ funds t (payer i xs) := by
      unfold costBoth cost
      rw [link.schedule t auth,payerKept link auth]
      exact can
    have ctx := link.mapping t auth
    obtain ⟨v,w,one,two⟩ := fundedBoth (mb := mb) (sb := sb) ctx ⟨ra,rr,ma,rs,budget⟩
    have second := (paid ctx one two).2.2.1
    have keep := (link.kept t v w mb sb auth ⟨one,two⟩).2
    obtain ⟨post,last,_⟩ := (finish keep second.zero mb sb).2.2 good fit
    exact ⟨post,(parsed link post).mpr ⟨t,auth,wr,mb,v,sb,w,⟨one,two⟩,last⟩⟩

def Receipt (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (o c d a r y : Raw) (id : UInt32) (cross : UInt8) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s i xs e o c d a r y id cross ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post i xs e o c d a r y id cross

theorem receipt (link : Linked s i xs e o c d a r y id cross) :
    Receipt s i xs e o c d a r y id cross (Create.entry i s) := by
  cases step : Create.entry i s with
  | ok v post => cases v;exact committed link step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link).mpr h
    rw [step] at ok
    contradiction

end Program.CreateListEntry
