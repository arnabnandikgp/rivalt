import LaneEndSigned

namespace Program.LaneEndProbe
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput
open BankTable (descriptor record)
open AccountView (dataPtr keyPtr)
variable {m p l q r f pid a d n len prior atoms : Ptr} {id : Key}
    {xs : List SerializedAccSpec} {i j used : Nat} {k : Bool}
    {e : FirmRule.Env} {find : List Bytes → Option Key}

open LaneEndCashFind
open LaneEndDomain (verify derive)
open LaneEndFind (answer)
open BankActiveProbe (ReadOnly)

def Failed {α : Type} (s : SvmState) (op : SolanaM α) :=
  ∃ code u, op s = .err code u ∧ traceOf u = traceOf s

theorem readonly {α : Type} {op : SolanaM α} (ro : ReadOnly op) (s : SvmState) :
    (∃ code, op s = .err code s) ∨ ∃ a, op s = .ok a s := by
  have same := ro s
  cases step : op s with
  | err code t =>
    rw [step] at same
    exact .inl ⟨code,by rw [show t = s from same]⟩
  | ok a t =>
    rw [step] at same
    exact .inr ⟨a,by rw [show t = s from same]⟩

theorem guardRead (m d b : Ptr) : ReadOnly (verify m d b) := by
  unfold verify
  exact BankActiveProbe.bind (LaneEndReads.sameKey _ _ _) fun _ =>
    BankActiveProbe.bind (by intro s;rfl) fun _ => BankActiveProbe.check _ _

theorem derived (room : 96 ≤ s.stackSp.toNat) (m d pid : Ptr) :
    Failed s (derive m d pid) ∨ ∃ u id, derive m d pid s = .ok (buf s+56) u ∧
      Frame s u 96 ∧ AccountImage.KeyAt u (buf s+56) id := by
  have pre := stored room d
  cases first : answer (buf s+56) (search (args s d) (buf s) 2 pid) with
  | none =>
    obtain ⟨c,t,no,tr⟩ := missing pre first (buf s)
    have none : domainKey d pid s = .err c t := (domainCall ..).trans no
    exact .inl ⟨c,t,by rw [derive,LaneEndCounter.fail none],tr⟩
  | some domain =>
    obtain ⟨t,call,fr,level,_⟩ := found pre rfl first
    have chosen : domainKey d pid s = .ok (buf s) t := by rw [domainCall,call];rfl
    rcases readonly (guardRead m d (buf s)) t with ⟨code,fail⟩|⟨⟨⟩,ok⟩
    · exact .inl ⟨code,t,by rw [derive,MakerClock.bind chosen,LaneEndCounter.fail fail],fr.trace⟩
    have mid := saved fr level
    cases next : answer (buf s+56) (search (revised t (buf s)) (buf s) 3 pid) with
    | none =>
      obtain ⟨c,u,no,tr⟩ := missing mid next (buf s+56)
      exact .inl ⟨c,u,by rw [derive,MakerClock.bind chosen,MakerClock.bind ok,cashCall,no],tr⟩
    | some id =>
      obtain ⟨u,hit,done,_,key⟩ := found mid (show (revised t (buf s)).stackSp = buf s from level) next
      refine .inr ⟨u,id,?_,done,key⟩
      rw [derive,MakerClock.bind chosen,MakerClock.bind ok,cashCall,hit]
      rfl

end Program.LaneEndProbe
