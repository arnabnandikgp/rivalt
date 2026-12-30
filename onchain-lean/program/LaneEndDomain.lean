import LaneEndCashFind

namespace Program.LaneEndDomain
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput OwnerScratch
open AccountView (dataPtr keyPtr)
variable {m p b r n q pid bump dest : Ptr} {bytes : Nat} {id : Key}
open LaneEndCashFind
open LaneEndFind (answer)
variable {d : Ptr} {domain : Raw} {find : List Bytes → Option Key}

def verify (m d b : Ptr) : SolanaM Unit := do
  requireKeyEq (b+56) (m+10) 6002
  SolanaM.require ((← loadU8 d 8) == 7) 6002

def derive (m d pid : Ptr) : SolanaM Ptr := do
  let b ← domainKey d pid
  verify m d b
  cashKey b pid

def request (find : List Bytes → Option Key) (domain : Raw) : Option Key := do
  guard (byte domain 8 == 7 && find (LaneEndWitness.domainSeeds domain) == some domain.account.key)
  find (LaneEndWitness.ledgerSeeds domain)

structure Service (s : SvmState) (d pid : Ptr) (domain : Raw) (find : List Bytes → Option Key) : Prop where
  domainResult : answer (buf s+56) (search (args s d) (buf s) 2 pid) =
    find (LaneEndWitness.domainSeeds domain)
  cashResult : ∀ t, search (args s d) (buf s) 2 pid = .ok 0 t →
    answer (buf s+56) (search (revised t (buf s)) (buf s) 3 pid) =
      find (LaneEndWitness.ledgerSeeds domain)

structure Context (s : SvmState) (m d pid : Ptr) (domain : Raw) (find : List Bytes → Option Key) : Prop where
  service : Service s d pid domain find
  name : Address.Stored s (m+10) domain.account.key
  data : BytesAt s d domain.data
  above : s.stackSp.toNat ≤ d.toNat
  size : domain.data.length = 82
  room : 96 ≤ s.stackSp.toNat

variable (ctx : Context s m d pid domain find)

include ctx in
theorem confirm (fr : Frame s t 96) (key : AccountImage.KeyAt t (b+56) id) :
    verify m d b t =
      if id = domain.account.key ∧ byte domain 8 = 7 then .ok () t else .err 6002 t := by
  have ms := ctx.size
  have im := OwnerScratch.keepInput ctx.data ctx.above (below fr)
  have tag : loadU8 d 8 t = .ok (byte domain 8) t :=
    congrArg (fun v => SvmStep.ok v t) (AccountImage.asByte im 8 (by omega))
  have same : pubkeyEq (b+56) (m+10) t = .ok (id == domain.account.key) t := by
    refine (pubkeyEq_ok_iff ..).mpr ⟨?_,rfl⟩
    rw [Bool.eq_iff_iff,beq_iff_eq,decide_eq_true_eq,AccountImage.keyEq key (keyAfter ctx.name fr).bytes.data]
  rw [verify,requireKeyEq,GovernRole.assoc,MakerClock.bind same]
  by_cases found : id = domain.account.key
  · have yes : SolanaM.require (id == domain.account.key) 6002 t = .ok () t := by rw [found,beq_self_eq_true];rfl
    rw [MakerClock.bind yes,MakerClock.bind tag]
    by_cases ver : byte domain 8 = 7
    · rw [ite_eq_left ⟨found,ver⟩,ver];rfl
    · rw [ite_eq_right (fun h => ver h.2),Bool.eq_false_iff.mpr (mt beq_iff_eq.mp ver)];rfl
  · rw [ite_eq_right (fun h => found h.1),Bool.eq_false_iff.mpr (mt beq_iff_eq.mp found)]
    rfl

def Result (s : SvmState) (m d pid : Ptr) : Option Key → Prop
  | none => ∃ c u, derive m d pid s = .err c u ∧ traceOf u = traceOf s
  | some k => ∃ u, derive m d pid s = .ok (buf s+56) u ∧ Frame s u 96 ∧
      AccountImage.KeyAt u (buf s+56) k

include ctx

theorem result : Result s m d pid (request find domain) := by
  have pre := stored ctx.room d
  unfold request
  cases first : find (LaneEndWitness.domainSeeds domain) with
  | none =>
    obtain ⟨c,t,no,tr⟩ := missing pre (ctx.service.domainResult.trans first) (buf s)
    have none : domainKey d pid s = .err c t := (domainCall ..).trans no
    simp [guard]
    refine ⟨c,t,?_,tr⟩
    rw [derive,LaneEndCounter.fail none]
  | some k =>
    obtain ⟨t,call,fr,level,key⟩ := found pre rfl (ctx.service.domainResult.trans first)
    have chosen : domainKey d pid s = .ok (buf s) t := by rw [domainCall,call];rfl
    have test := confirm ctx fr key
    by_cases ok : k = domain.account.key ∧ byte domain 8 = 7
    · rw [ite_eq_left ok] at test
      simp only [ok.1,ok.2,beq_self_eq_true,Bool.and_self,guard,ite_true,Option.bind_eq_bind,
        Option.pure_def,Option.bind_some]
      have mid := saved fr level
      cases second : find (LaneEndWitness.ledgerSeeds domain) with
      | none =>
        obtain ⟨c,u,no,tr⟩ := missing mid ((ctx.service.cashResult t call).trans second) (buf s+56)
        refine ⟨c,u,?_,tr⟩
        rw [derive,MakerClock.bind chosen,MakerClock.bind test,cashCall,no]
      | some id =>
        obtain ⟨u,foundKey,done,_,storedKey⟩ :=
          found mid (show (revised t (buf s)).stackSp = buf s from level) ((ctx.service.cashResult t call).trans second)
        refine ⟨u,?_,done,storedKey⟩
        rw [derive,MakerClock.bind chosen,MakerClock.bind test,cashCall,foundKey]
        rfl
    · rw [ite_eq_right ok] at test
      have no : (byte domain 8 == 7 && some k == some domain.account.key) = false := by
        apply Bool.eq_false_iff.mpr
        intro pass
        simp only [Bool.and_eq_true,beq_iff_eq,Option.some.injEq] at pass
        exact ok pass.symm
      rw [no]
      refine ⟨6002,t,?_,fr.trace⟩
      rw [derive,MakerClock.bind chosen,LaneEndCounter.fail test]

end Program.LaneEndDomain
