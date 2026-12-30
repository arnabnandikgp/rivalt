import PackedArguments
import PackedRule

namespace Program.PackedIdentity
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountImage (KeyAt keyEq asKey asByte)
open CollectSequence (bind)
variable {s t : SvmState} {p m k name derived : Ptr} {page ma ip : Raw}
    {address : Key} {bump : UInt8} {rt : StartRule.Runtime}

def Bound (rt : StartRule.Runtime) (page ma ip : Raw) :=
  page.data.take 8 = [110,16,26,69,189,219,27,203] ∧ byte page 8 = 1 ∧
  byte page 106 < 2 ∧ key page 10 = ma.account.key ∧ key page 42 = ip.account.key ∧
  rt.find (PackedRule.pageSeeds ma ip (byte page 106)) = some (page.account.key,byte page 9)

theorem header (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (parent : KeyAt s m ma.account.key) (position : KeyAt s k ip.account.key)
    (account : KeyAt s name page.account.key)
    (find : rt.find (PackedRule.pageSeeds ma ip (byte page 106)) = some (address,bump))
    (result : KeyAt s derived address) :
    PageOrderRequest.header p m k name derived bump s = .ok () t ↔
      Bound rt page ma ip ∧ t = s := by
  have mm := keyEq (asKey im 10 (by omega)) parent
  have pp := keyEq (asKey im 42 (by omega)) position
  have addr := keyEq account result
  have ver : s.readU8 (p+8) = byte page 8 := asByte im 8 (by omega)
  have stored : s.readU8 (p+9) = byte page 9 := asByte im 9 (by omega)
  have num : s.readU8 (p+106) = byte page 106 := asByte im 106 (by omega)
  have disc : s.readU64 (p+0) = 0xcb1bdbbd451a106e ↔
      page.data.take 8 = [110,16,26,69,189,219,27,203] := by
    have d := FundChunk.part im 0 8 (by omega)
    have eq := AccountImage.tagEq d (by rw [List.length_take,List.length_drop];omega)
      0xcb1bdbbd451a106e
    rw [List.take_take,Nat.min_self,List.drop_zero] at eq
    exact eq
  rw [PageOrderRequest.header,bind (RouteRule.wordLoad ..)]
  simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,loadU8_ok_iff,require_ok_iff,
    Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,Bound,find,Option.some.injEq,Prod.mk.injEq,disc]
  constructor
  · rintro ⟨_,⟨tag,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨⟨⟨v,b⟩,i⟩,rfl⟩,
      _,⟨a,rfl⟩,_,⟨m1,rfl⟩,p1,same⟩
    exact ⟨⟨tag,ver.symm.trans v,num ▸ i,mm.mp m1,pp.mp p1,(addr.mp a).symm,b.symm.trans stored⟩,same⟩
  · rintro ⟨⟨tag,v,i,m1,p1,a,b⟩,same⟩
    exact ⟨_,⟨tag,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨⟨⟨ver.trans v,stored.trans b.symm⟩,num.symm ▸ i⟩,rfl⟩,_,⟨addr.mpr a.symm,rfl⟩,
      _,⟨mm.mpr m1,rfl⟩,pp.mpr p1,same⟩

end Program.PackedIdentity
