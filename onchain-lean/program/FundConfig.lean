import ObserveFundHost
import FundContext

namespace Program.FundConfig
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

/-! FundingWire.context checks the hourly cap. The sample entry does
not read it, so justify this bound on initialized configurations and
transport it across every edit confined to the retained mark. -/
def Valid (f : Raw) := (FundingWire.config f).cap ≤ 10000

theorem cap (f : Raw) : (FundingWire.config f).cap = Wire.read f.data 51 2 := by
  unfold FundingWire.config Epoch.schedule
  split <;> rfl

theorem parameter {ix : Bytes} {n : UInt64} (form : ObserveTerms.Form ix n) (m : Raw) (b : UInt8) :
    Wire.read (ObserveFundHost.data m b ix n) 51 2 = Wire.read ix 17 2 := by
  have len := form.size
  have size : 11 ≤ (ix.drop 8).length := by rw [List.length_drop];omega
  rw [ObserveFundHost.data,Wire.read,Wire.read,List.append_assoc,show 51 = 42+9 by rfl,
    ← ObserveFundRecord.widthHeader m b false,List.drop_append,
    List.drop_eq_nil_of_le (by omega),List.nil_append,Nat.add_sub_cancel_left,
    List.drop_append_of_le_length (by omega)]
  rw [List.take_append_of_le_length (by rw [List.length_drop];omega),List.drop_drop]

theorem setup {ix : Bytes} {n : UInt64} {e : Env} {o c d m st a f x y snap fund acc : Raw}
    {oracle : Key} {lookup : Governance.Derive} (form : ObserveTerms.Form ix n)
    (ok : Observation.dispatch e oracle lookup ix [o,c,d,m,st,a,f,x,y] =
      some ([o,c,d,m,st,snap,fund,acc,y],[])) : Valid fund := by
  obtain ⟨b,k,approved,_,rfl,_⟩ := (ObserveFundHost.host form e oracle lookup ..).mp ok
  obtain ⟨_,_,_,_,_,_,_,_,_,valid,_⟩ := approved
  rw [Valid,cap]
  change Wire.read (ObserveFundHost.data m b ix n) 51 2 ≤ 10000
  rw [parameter form]
  exact valid.2.2.1

theorem retained {f g : Raw} (cfg : Valid f) (prefixEq : g.data.take 53 = f.data.take 53) :
    Valid g := by
  have eq (xs : Bytes) : Wire.read xs 51 2 = Wire.read (xs.take 53) 51 2 := by
    rw [Wire.read,Wire.read,List.drop_take]
    rw [List.take_take];rfl
  rw [Valid,cap,eq,prefixEq,← eq,← cap]
  exact cfg

end Program.FundConfig
