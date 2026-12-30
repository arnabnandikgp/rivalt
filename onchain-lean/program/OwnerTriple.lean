import OwnerThree

namespace Program.OwnerTriple
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerEntry OwnerThree OwnerErrors OwnerEvents

def logged (s : SvmState) (es : List Bytes) : SvmState :=
  {s with logs := s.logs ++ es.map (fun bs => "Program data: " ++ LogData.encode bs)}

theorem noneLogged (s : SvmState) : logged s [] = s := by simp [logged]

structure Effects (s post : SvmState) (m p : Ptr) (a c : Raw) (es : List Bytes) : Prop where
  first : OwnerImage.BytesAt post m a.data
  second : OwnerImage.BytesAt post p c.data
  frame : ∀ x : Ptr, s.stackSp.toNat ≤ x.toNat →
    ¬inSpanNat m a.data.length x → ¬inSpanNat p c.data.length x → post.mem x = s.mem x
  trace : traceOf post = traceOf (logged s es)

def Matches (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (r : Runtime)
    (now : RiskWire.Clock) (o a c : Raw) (data : Bytes) (step : SvmStep Unit) : Prop :=
  let host := OwnerContract.receipt r now data [o,a,c]
  reason step = OwnerFault.first (OwnerFault.checks r now data [o,a,c]) ∧
  match step with
  | .err _ _ => host = (false,[o,a,c],[]) ∧ OwnerReceipt.visible s step = s ∧ observed step = traceOf s
  | .ok _ post => ∃ u v es, host = (true,[o,u,v],es) ∧
      Effects s post (parent i xs) (second i xs) u v es ∧ OwnerBook.Preserved [o,a,c] [o,u,v]

theorem failure {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {t : SvmState}
    {now : RiskWire.Clock} {code : Ptr} (silent : traceOf t = traceOf s)
    (fault : OwnerFault.first (OwnerFault.checks r now data [o,a,c]) = some (.custom code.toNat)) :
    Matches s i xs r now o a c data (.err code t) :=
  ⟨fault.symm,OwnerFault.rollback _ _ _ _ _ fault,rfl,silent⟩

theorem success {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {post : SvmState}
    {now : RiskWire.Clock} {u v : Raw} {es : List Bytes}
    (ne : data ≠ [116,223,191,72,63,82,23,90])
    (host : Venue.Owner.dispatch r now data [o,a,c] = some ([o,u,v],es))
    (eff : Effects s post (parent i xs) (second i xs) u v es) :
    Matches s i xs r now o a c data (.ok () post) := by
  have eq : Membership.dispatch r now data [o,a,c] = some ([o,u,v],es) := by
    simpa only [Membership.dispatch,beq_iff_eq,ite_eq_right ne] using host
  have valid := (OwnerFault.valid ..).mpr (by rw [eq]; rfl)
  refine ⟨valid.symm,u,v,es,?_,eff,OwnerBook.three host⟩
  rw [OwnerContract.receipt,eq]; rfl

def Agrees (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (r : Runtime)
    (now : RiskWire.Clock) (o a c : Raw) (data : Bytes) : Prop :=
  (GovernProof.Success (Owner.entry i s) ↔ ∃ z, OwnerContract.Contract r now data [o,a,c] z) ∧
  ∀ post, Owner.entry i s = .ok () post →
    ∃ u v es, OwnerContract.Contract r now data [o,a,c] ([o,u,v],es) ∧
      Effects s post (parent i xs) (second i xs) u v es ∧ OwnerBook.Preserved [o,a,c] [o,u,v]

theorem decisions {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {now : RiskWire.Clock} {P : Prop}
    (source : ∀ post, Owner.entry i s = .ok () post → P)
    (host : ∀ z, Membership.dispatch r now data [o,a,c] = some z → P)
    (canonical : P → Matches s i xs r now o a c data (Owner.entry i s)) :
    Agrees s i xs r now o a c data := by
  have accepted (post : SvmState) (ok : Owner.entry i s = .ok () post) :
      ∃ u v es, OwnerContract.Contract r now data [o,a,c] ([o,u,v],es) ∧
        Effects s post (parent i xs) (second i xs) u v es ∧ OwnerBook.Preserved [o,a,c] [o,u,v] := by
    have actual := canonical (source post ok)
    rw [ok] at actual
    obtain ⟨u,v,es,rcpt,eff,same⟩ := actual.2
    exact ⟨u,v,es,(OwnerContract.committed ..).mp rcpt,eff,same⟩
  refine ⟨⟨?_,?_⟩,accepted⟩
  · rintro ⟨post,ok⟩
    obtain ⟨u,v,es,rule,_⟩ := accepted post ok
    exact ⟨_,rule⟩
  · rintro ⟨z,h⟩
    have actual := canonical (host z ((OwnerContract.dispatch_iff ..).mpr h))
    cases step : Owner.entry i s with
    | ok val post => exact ⟨post,by cases val; rfl⟩
    | err code scratch =>
      rw [step] at actual
      exact False.elim ((OwnerContract.refused ..).mp actual.2.1 ⟨z,h⟩)

end Program.OwnerTriple
