import BankMarketFields

namespace Program.BankMarketRead
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority
open BankRetain BankRegion BankWidth OwnerEvents
variable {x y z : Raw} {event : Bytes} {writes : Nat → Prop}
open BankGovern
open BankMarketFields

def Fields (ix : Bytes) (m u x y : Raw) :=
  (word y 42).toNat = (word u 42).toNat+1 ∧ y.data.take 42 = u.data.take 42 ∧
  (ix.length = 17 ∧ x = m ∧ byte y 50 = UInt8.ofNat (read ix 16 1) ∧
    transition (byte u 50) (byte y 50) = true ∨
   ix.length = 52 ∧ x.data.take 47 = m.data.take 47 ∧ x.data.drop 47 = GovernEdit.config ix ∧
    byte u 50 = 0 ∧ byte y 50 = byte u 50)

theorem changed {g c d m u : Raw} {ix : Bytes} {logs : List Bytes}
    (rule : GovernContract.Contract e ix [g,c,d,m,u] ([g,c,d,x,y],logs)) :
    logs = [] ∧ Fields ix m u x y := by
  obtain ⟨_,pair,change⟩ := rule
  have ms := pair.2.2.2.2.1.2.2.1
  have us := pair.2.2.2.2.2.2.2.1
  rcases change with ⟨_,len,rev,edge,n,hn,eq⟩ | ⟨_,len,rev,init,_,_,_,_,n,hn,eq⟩
  · cases eq
    obtain ⟨seq,status,head⟩ := statusBytes u us (UInt8.ofNat (read ix 16 1)) n
    refine ⟨rfl,?_,head,Or.inl ⟨len,rfl,status,?_⟩⟩
    · exact (congrArg UInt64.toNat seq).trans (hn.trans (by rw [rev]))
    · exact (congrArg (transition (byte u 50)) status).trans ((status_iff ..).mpr edge)
  · cases eq
    obtain ⟨seq,status,head,first,last⟩ := configBytes m u ms us ix n
    exact ⟨rfl,(congrArg UInt64.toNat seq).trans (hn.trans (by rw [rev])),head,
      Or.inr ⟨len,first,last,init,status⟩⟩

theorem readback (count : xs.length = 5) (agree : Result s p xs len e (Govern.entry p s))
    (ok : Govern.entry p s = .ok () t) :
    traceOf t = traceOf s ∧
    Fields (GovernArgs.arguments (message s p xs len)) (row s p xs 3) (row s p xs 4) (row t p xs 3) (row t p xs 4) := by
  obtain ⟨g,c,d,logs,rule,trace⟩ := BankGovernPost.post agree ok (by omega)
  rw [five count,five count,g,c,d] at rule
  obtain ⟨rfl,fields⟩ := changed rule
  rw [OwnerTriple.noneLogged] at trace
  exact ⟨trace,fields⟩

theorem staleReport (count : xs.length = 5) (agree : Result s p xs len e (Govern.entry p s))
    (ok : Govern.entry p s = .ok () t) (current : Env) (r b a f x : Raw) (report : Bytes)
    (prior : word a 169 = word (row s p xs 4) 42) :
    FundingWire.dispatch current report [r,row t p xs 2,row t p xs 3,row t p xs 4,b,a,f,x] = none := by
  have rev := (readback count agree ok).2.1
  apply RoleUse.stale
  rw [prior]
  intro eq
  rw [eq] at rev
  omega

end Program.BankMarketRead
