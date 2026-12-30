import BankActiveShard

namespace Program.BankActiveRequired
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open BankActiveInput GovernInput GovernCheck
variable {used : Nat} {w : SvmState}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m code : Ptr}
open BankActiveFront BankActiveChecks

structure Admin (xs : List SerializedAccSpec) (id : Pubkey) : Prop where
  parents : BankParents.Parents xs id
  markets : BankBody.Markets xs id
  risk : Field xs 5 243 id

structure Reserves (xs : List SerializedAccSpec) (id : Pubkey) : Prop where
  insurance : Field xs 6 92 id
  fees : Field xs 7 69 id
  budget : Field xs 8 76 id
  layout : Field xs 9 64 id

structure Body (xs : List SerializedAccSpec) (id : Pubkey) : Prop where
  admin : Admin xs id
  reserves : Reserves xs id
  counters : ∀ i, 10 ≤ i → i < 14 → Field xs i 59 id

variable (h : BankObserved.Input s p xs len) (space : 1312 < s.stackSp.toNat)
include h space

theorem authority (n : xs.length = 14)
    (ok : ActivateAdmission.authorize (ActivateRoute.slots p xs len) s = .ok () t) :
    Admin xs (receiver s p xs len) ∧ Frame s t 448 := by
  simp only [ActivateAdmission.authorize,ActivateAdmission.admin,ObserveAccess.authorize,bind_ok_iff,
    OwnerContext.one,requireWritable_ok_iff] at ok
  obtain ⟨u,⟨a,gov,mk⟩,v,⟨_,eq⟩,snap⟩ := ok
  subst v
  obtain ⟨parents,f⟩ := BankParents.authority h (by omega) gov
  obtain ⟨mc,⟨_,g,sc⟩,market⟩ := BankActiveFront.market (by have := f.level;omega) mk
  have first : Frame s u 336 := compose f market
  obtain ⟨ac,fr⟩ := BankActiveChecks.risk (by have := first.level;omega) snap
  exact ⟨⟨parents,⟨BankDescriptor.passed h (by omega) f mc,
    BankDescriptor.passed h (by omega) (compose f g) sc⟩,BankDescriptor.passed h (by omega) first ac⟩,
    compose first fr⟩

theorem assets (n : xs.length = 14) (prev : Frame s t 448)
    (ok : ActivateAdmission.assets (ActivateRoute.slots p xs len) t = .ok () u) :
    Reserves xs (receiver s p xs len) ∧ Frame s u 856 := by
  simp only [ActivateAdmission.assets,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,ins,w,fee,z,budget,last⟩ := ok
  obtain ⟨ic,g⟩ := BankActiveChecks.insurance (by have := prev.level;omega) ins
  have one : Frame s v 536 := compose prev g
  obtain ⟨fc,j⟩ := BankActiveLane.lane (budget := false) (by have := one.level;omega) fee
  have two : Frame s w 648 := compose one j
  obtain ⟨bc,k⟩ := BankActiveLane.lane (budget := true) (by have := two.level;omega) budget
  have three : Frame s z 760 := compose two k
  obtain ⟨lc,l⟩ := BankActiveChecks.layout (by have := three.level;omega) last
  exact ⟨⟨BankDescriptor.passed h (by omega) prev ic,BankDescriptor.passed h (by omega) one fc,
    BankDescriptor.passed h (by omega) two bc,BankDescriptor.passed h (by omega) three lc⟩,
    compose three l⟩

theorem counters (n : xs.length = 14) (prev : Frame s t 856)
    (ok : ActivateAdmission.counters (ActivateRoute.slots p xs len) t = .ok () u) :
    ∀ i, 10 ≤ i → i < 14 → Field xs i 59 (receiver s p xs len) := by
  simp only [ActivateAdmission.counters,ActivateCounters.check,bind_ok_iff] at ok
  obtain ⟨_,v,a,_,w,b,_,z,c,_,_,d,_⟩ := ok
  obtain ⟨ac,g⟩ := BankActiveShard.counter (by have := prev.level;omega) a
  have one : Frame s v 960 := compose prev g
  obtain ⟨bc,j⟩ := BankActiveShard.counter (by have := one.level;omega) b
  have two : Frame s w 1064 := compose one j
  obtain ⟨cc,k⟩ := BankActiveShard.counter (by have := two.level;omega) c
  have three : Frame s z 1168 := compose two k
  obtain ⟨dc,_⟩ := BankActiveShard.counter (by have := three.level;omega) d
  intro i lo hi
  have : i = 10 ∨ i = 11 ∨ i = 12 ∨ i = 13 := by omega
  rcases this with rfl|rfl|rfl|rfl
  · exact BankDescriptor.passed h (by omega) prev ac
  · exact BankDescriptor.passed h (by omega) one bc
  · exact BankDescriptor.passed h (by omega) two cc
  · exact BankDescriptor.passed h (by omega) three dc

theorem required (ok : Activate.entry p s = .ok () t) :
    xs.length = 14 ∧ (message s p xs len).take 8 = ActivateRoute.tag ∧ Body xs (receiver s p xs len) := by
  obtain ⟨n,tag,_,admission⟩ := gates h.wire h.low ok
  simp only [ActivateAdmission.check,bind_ok_iff,OwnerContext.one] at admission
  obtain ⟨v,auth,w,funds,shards⟩ := admission
  obtain ⟨admin,f⟩ := authority h space n auth
  obtain ⟨res,g⟩ := assets h space n f funds
  exact ⟨n,tag,admin,res,counters h space n g shards⟩

end Program.BankActiveRequired
